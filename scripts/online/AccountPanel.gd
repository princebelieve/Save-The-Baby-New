extends Node

var game: Game
var account: Node
var purchases: Node
var _owner := ""
var _pending_login: Dictionary = {}
var _login_dialog: AcceptDialog
var _login_spinner: ProgressBar
var _login_status: Label
var _login_buttons: Array[Button] = []
var _background_status := ""
var _operation_dialog: AcceptDialog
var _operation_busy := false
var _operation_notice := ""
var _login_dialog_size := Vector2i(680, 900)
var _covered_navigation: Array[Control] = []
const OWNER_PATH := "user://progress_owner.cfg"
const SOCIAL_QUEUE_PATH := "user://social_queue.cfg"
const SOCIAL_CHALLENGE_PATH := "user://social_challenge.cfg"
const SOCIAL_INCOMING_PATH := "user://social_incoming_challenge.cfg"
var _social_link_timer: Timer
var _opening_social_link := false
var _last_opened_social_code := ""

func initialize(current_game: Game) -> void:
	game = current_game
	account = get_node("/root/CloudAccount")
	purchases = get_node("/root/CoinPurchases")
	if preload("res://scripts/debug/DeveloperTools.gd").enabled():
		return
	var owner := ConfigFile.new()
	if owner.load(OWNER_PATH) == OK:
		_owner = str(owner.get_value("profile","owner",""))
	account.login_completed.connect(_on_login_completed)
	account.changed.connect(_check_pending_social_link)
	account.login_starting.connect(_on_login_starting)
	account.login_browser_opened.connect(_on_login_browser_opened)
	account.login_start_failed.connect(_on_login_start_failed)
	account.login_status_changed.connect(_on_login_status_changed)
	account.logged_out.connect(_on_logout)
	account.message.connect(_notice)
	purchases.message.connect(_notice)
	account.background_message.connect(_background_notice)
	purchases.background_message.connect(_background_notice)
	_social_link_timer = Timer.new()
	_social_link_timer.wait_time = 1.0
	_social_link_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_social_link_timer.timeout.connect(_check_pending_social_link)
	add_child(_social_link_timer)
	_social_link_timer.start()
	if account.signed_in() and _owner == account.user_id:
		account.resume_sync()
	elif account.signed_in():
		_recover_login.call_deferred()

func _recover_login() -> void:
	var profile: Dictionary = await account.download()
	if not profile.has("error"):
		_on_login_completed(profile)

func _snapshot() -> Dictionary:
	var portraits: Dictionary = game._campaign_progress.get_value("daily", "portraits", {})
	var normalized := DailyActivities.normalize_portrait_collection(portraits)
	if normalized != portraits:
		game._campaign_progress.set_value("daily", "portraits", normalized)
	var result: Dictionary = {}
	for section in game._campaign_progress.get_sections():
		var values: Dictionary = {}
		for key in game._campaign_progress.get_section_keys(section):
			values[key] = game._campaign_progress.get_value(section,key)
		result[section] = values
	return result

func local_changed() -> void:
	if preload("res://scripts/debug/DeveloperTools.gd").enabled():
		return
	if account.signed_in() and _owner == account.user_id:
		account.queue_save(_snapshot())

func _safe_menu() -> bool:
	return game._launch_layer != null or game._campaign_layer != null or game._result_layer != null or game._briefing_layer != null

func show_account() -> void:
	if _operation_busy: return
	if is_instance_valid(_login_dialog) and not _login_dialog.is_queued_for_deletion():
		if not _login_dialog.visible:
			_cover_navigation()
			_login_dialog.popup_centered_clamped(_login_dialog_size)
		return
	if preload("res://scripts/debug/DeveloperTools.gd").enabled():
		_notice("Accounts and purchases are disabled in Developer Play. This session uses a separate test save.")
		return
	if not _safe_menu():
		_notice("You can sign in from the title screen, campaign map, or level result. Finish this attempt first; your board stays here.")
		return
	if not _pending_login.is_empty():
		var pending := _pending_login
		_pending_login = {}
		_on_login_completed(pending)
		return
	if purchases.busy or account.busy:
		_notice("A purchase or sync is still running. Try again when it finishes.")
		return
	var dialog := AcceptDialog.new()
	_login_dialog = dialog
	_login_buttons.clear()
	dialog.set_meta("custom_heading", true)
	game._prepare_dialog(dialog)
	var destination_border := StyleBoxFlat.new()
	destination_border.bg_color = Color("#dcf6f2")
	destination_border.border_color = Color("#38b4a9")
	destination_border.set_border_width_all(3)
	destination_border.set_corner_radius_all(28)
	destination_border.set_content_margin_all(16)
	dialog.add_theme_stylebox_override("embedded_border", destination_border)
	var destination_panel := StyleBoxFlat.new()
	destination_panel.bg_color = Color("#fbfffe")
	destination_panel.border_color = Color("#9de2d9")
	destination_panel.set_border_width_all(2)
	destination_panel.set_corner_radius_all(24)
	destination_panel.set_content_margin_all(20)
	dialog.add_theme_stylebox_override("panel", destination_panel)
	dialog.title = ""
	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(minf(600,game.get_viewport_rect().size.x*0.9),0)
	content.add_theme_constant_override("separation",16)
	var profile_card := MobileGameUI.card(content, Color("#d9f5f1"))
	var profile_row := HBoxContainer.new()
	profile_row.alignment = BoxContainer.ALIGNMENT_CENTER
	profile_row.add_theme_constant_override("separation", 14)
	profile_card.add_child(profile_row)
	MobileGameUI.image(profile_row, "res://assets/sprites/ui/icons/nav_account.svg", Vector2(82, 82))
	var profile_copy := MobileGameUI.column(profile_row, 4)
	profile_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var heading := Label.new()
	heading.text = "ACCOUNT & PROGRESS"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	heading.add_theme_font_override("font",Game.DISPLAY_FONT)
	heading.add_theme_font_size_override("font_size",34)
	heading.add_theme_color_override("font_color",Color("#145761"))
	profile_copy.add_child(heading)
	var status := Label.new()
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_override("font",Game.DISPLAY_FONT)
	status.add_theme_font_size_override("font_size",22)
	status.add_theme_color_override("font_color",Color("#24525b"))
	status.text = ("%s\nGoogle account connected" % account.player_name) if account.signed_in() else "Playing as a guest. Sign in with Google to sync progress across devices."
	if not _background_status.is_empty():
		status.text += "\n" + _background_status
	profile_copy.add_child(status)
	if not account.configured():
		status.text = "Google account sign-in is unavailable right now. You can continue playing as a guest."
	if not account.signed_in():
		_button(content,"SIGN IN WITH GOOGLE",_sign_in,not account.configured(),true)
		_login_spinner = ProgressBar.new()
		_login_spinner.indeterminate = true
		_login_spinner.custom_minimum_size = Vector2(0,20)
		_login_spinner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var spinner_track := StyleBoxFlat.new()
		spinner_track.bg_color = Color("#e8dcc2")
		spinner_track.set_corner_radius_all(8)
		_login_spinner.add_theme_stylebox_override("background",spinner_track)
		var spinner_fill := StyleBoxFlat.new()
		spinner_fill.bg_color = Color("#946333")
		spinner_fill.set_corner_radius_all(8)
		_login_spinner.add_theme_stylebox_override("fill",spinner_fill)
		_login_spinner.hide()
		content.add_child(_login_spinner)
		_login_status = Label.new()
		_login_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_login_status.add_theme_font_override("font",Game.DISPLAY_FONT)
		_login_status.add_theme_font_size_override("font_size",21)
		_login_status.add_theme_color_override("font_color",Color("#4b3424"))
		_login_status.hide()
		content.add_child(_login_status)
		if account.login_in_progress():
			_on_login_starting()
			_on_login_status_changed("Waiting for Google sign-in. Finish in your browser, then tap Return to game.")
			_button(content,"CHECK SIGN-IN STATUS",account.resume_login,false,true)
			_on_login_browser_opened()
	else:
		_button(content,"SAVE TO CLOUD",_upload)
		_button(content,"LOAD CLOUD PROGRESS",_confirm_download)
		if account.conflict:
			status.text += "\nAnother device has newer progress. Load the cloud save to resolve the conflict."
		_button(content,"SIGN OUT",_sign_out)
		_button(content,"DELETE ONLINE ACCOUNT",_confirm_delete)
		_button(content,"FRIENDS & WEEKLY RALLY",_show_social,_owner != account.user_id or account.conflict or account.busy)
	var review_label := Label.new()
	review_label.text = "PLAY STORE"
	_style_section_label(review_label)
	content.add_child(review_label)
	_button(content, "RATE SAVE THE BABY", PlayReviewPrompt.open_store_listing)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	var scroll_height := mini(760, int(game.get_viewport_rect().size.y * 0.60))
	scroll.custom_minimum_size = Vector2(content.custom_minimum_size.x, scroll_height)
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	_style_account_scrollbar(scroll.get_v_scroll_bar())
	var dialog_content := VBoxContainer.new()
	dialog_content.custom_minimum_size = Vector2(content.custom_minimum_size.x, scroll_height + 142)
	dialog_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dialog_content.add_theme_constant_override("separation", 0)
	dialog.add_child(dialog_content)
	dialog_content.add_child(scroll)
	var nav_area := Control.new()
	nav_area.custom_minimum_size = Vector2(0, 142)
	nav_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dialog_content.add_child(nav_area)
	game._build_bottom_navigation(nav_area)
	_cover_navigation()
	game.add_child(dialog)
	dialog.tree_exiting.connect(_restore_navigation)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.get_ok_button().text = "CLOSE"
	dialog.canceled.connect(dialog.queue_free)
	_login_dialog_size = Vector2i(int(content.custom_minimum_size.x + 56), scroll_height + 270)
	dialog.popup_centered_clamped(_login_dialog_size)


func hide_for_navigation() -> void:
	if is_instance_valid(_login_dialog) and _login_dialog.visible:
		_login_dialog.hide()
	_restore_navigation()


func _cover_navigation() -> void:
	_restore_navigation()
	if not is_instance_valid(game):
		return
	for node in game.find_children("BottomNavigation", "PanelContainer", true, false):
		var bar := node as Control
		if bar != null and bar.visible:
			_covered_navigation.append(bar)
			bar.hide()


func _restore_navigation() -> void:
	for bar in _covered_navigation:
		if is_instance_valid(bar):
			bar.show()
	_covered_navigation.clear()
func _style_section_label(label: Label) -> void:
	label.add_theme_font_override("font",Game.DISPLAY_FONT)
	label.add_theme_font_size_override("font_size",32)
	label.add_theme_color_override("font_color",Color("#80502b"))

func _style_account_scrollbar(scrollbar: VScrollBar) -> void:
	for style_name in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var style := StyleBoxFlat.new()
		style.set_corner_radius_all(8)
		style.set_content_margin_all(3)
		style.bg_color = Color("#e8dcc2") if style_name == "scroll" else Color("#b58a52")
		if style_name == "grabber_highlight":
			style.bg_color = Color("#946333")
		scrollbar.add_theme_stylebox_override(style_name,style)

func _sign_in() -> void:
	var owner_mode := "guardian" if account.needs_parent_account() else "adult"
	account.set_account_owner_mode(owner_mode)
	account.sign_in("self" if owner_mode == "adult" else "guardian")

func _show_social(initial_challenge_code := "") -> void:
	if not account.signed_in() or _owner != account.user_id or account.conflict:
		_notice("Load this Google account's cloud progress before opening Friends & Events.")
		return
	if initial_challenge_code.is_empty():
		var pending := ConfigFile.new()
		if CampaignProgressStore.read(pending,SOCIAL_INCOMING_PATH) == OK:
			initial_challenge_code = str(pending.get_value("challenge","code",""))
	if not initial_challenge_code.is_empty():
		_last_opened_social_code = initial_challenge_code
	open_social_hub(initial_challenge_code)


func open_social_hub(initial_challenge_code := "") -> void:
	if preload("res://scripts/debug/DeveloperTools.gd").enabled():
		_notice("Friends & Events are disabled in Developer Play.")
		return
	var hub := preload("res://scripts/online/SocialHub.gd").new()
	hub.configure(self)
	hub.initial_challenge_code = initial_challenge_code
	game.add_child(hub)
	_opening_social_link = false

func _check_pending_social_link() -> void:
	if not is_instance_valid(game) or _opening_social_link:
		return
	var pending := ConfigFile.new()
	if CampaignProgressStore.read(pending,SOCIAL_INCOMING_PATH) != OK:
		if not Engine.has_singleton("SocialBridge"):
			return
		var code := str(Engine.get_singleton("SocialBridge").consumeChallengeLink())
		if code.is_empty():
			return
		pending.set_value("challenge","code",code)
		if CampaignProgressStore.write(pending,SOCIAL_INCOMING_PATH) != OK:
			_notice("Challenge link received. Keep the invite page open and try again from Friends & Events.")
			return
	if not _safe_menu():
		return
	if account.signed_in() and _owner == account.user_id and not account.conflict:
		var code := str(pending.get_value("challenge","code",""))
		if code == _last_opened_social_code:
			return
		_last_opened_social_code = code
		_opening_social_link = true
		_show_social(code)
	elif not account.signed_in():
		show_account()

func record_social_play_result(level_id: int, won: bool, stars: int, moves_remaining: int) -> void:
	if preload("res://scripts/debug/DeveloperTools.gd").enabled():
		return
	var queue := ConfigFile.new()
	if CampaignProgressStore.read(queue,SOCIAL_QUEUE_PATH) != OK:
		queue.clear()
	if won:
		var levels: Array = queue.get_value("competition","levels",[])
		var found := false
		for entry in levels:
			if int(entry.get("level_id",0)) == level_id:
				found = true
				break
		if not found:
			levels.append({"level_id":level_id,"queued_at":TimeHelper.current_unix_time()})
		queue.set_value("competition","levels",levels)
	var challenge := ConfigFile.new()
	if CampaignProgressStore.read(challenge,SOCIAL_CHALLENGE_PATH) == OK and bool(challenge.get_value("challenge","playing",false)) and int(challenge.get_value("challenge","level_id",0)) == level_id and not bool(challenge.get_value("challenge","result_pending",false)):
		challenge.set_value("challenge","result_pending",true)
		challenge.set_value("challenge","won",won)
		challenge.set_value("challenge","stars",stars)
		challenge.set_value("challenge","moves_remaining",moves_remaining)
		challenge.set_value("challenge","playing",false)
		CampaignProgressStore.write(challenge,SOCIAL_CHALLENGE_PATH)
	CampaignProgressStore.write(queue,SOCIAL_QUEUE_PATH)

func store_social_challenge(code: String, level_id: int, role: String) -> void:
	var challenge := ConfigFile.new()
	challenge.set_value("challenge","code",code)
	challenge.set_value("challenge","level_id",level_id)
	challenge.set_value("challenge","role",role)
	challenge.set_value("challenge","playing",false)
	challenge.set_value("challenge","result_pending",false)
	CampaignProgressStore.write(challenge,SOCIAL_CHALLENGE_PATH)

func load_social_challenge() -> Dictionary:
	var challenge := ConfigFile.new()
	if CampaignProgressStore.read(challenge,SOCIAL_CHALLENGE_PATH) != OK:
		return {}
	return {"code":str(challenge.get_value("challenge","code","")),"level_id":int(challenge.get_value("challenge","level_id",0)),"role":str(challenge.get_value("challenge","role","")),"playing":bool(challenge.get_value("challenge","playing",false)),"result_pending":bool(challenge.get_value("challenge","result_pending",false)),"won":bool(challenge.get_value("challenge","won",false)),"stars":int(challenge.get_value("challenge","stars",0)),"moves_remaining":int(challenge.get_value("challenge","moves_remaining",0))}

func set_social_challenge_playing() -> void:
	var challenge := ConfigFile.new()
	if CampaignProgressStore.read(challenge,SOCIAL_CHALLENGE_PATH) != OK:
		return
	challenge.set_value("challenge","playing",true)
	challenge.set_value("challenge","result_pending",false)
	CampaignProgressStore.write(challenge,SOCIAL_CHALLENGE_PATH)

func _on_login_starting() -> void:
	if not is_instance_valid(_login_dialog): return
	for button in _login_buttons:
		if not is_instance_valid(button): continue
		if not button.has_meta("idle_caption"): button.set_meta("idle_caption", button.text)
		button.disabled = true
		button.text = "Signing in…"
	_login_dialog.get_ok_button().disabled = false
	_login_spinner.show()
	_login_status.text = "Preparing Google sign-in..."
	_login_status.show()

func _on_login_browser_opened() -> void:
	_on_login_status_changed("Finish signing in with Google, then tap Return to game in the browser.")
	if is_instance_valid(_login_dialog) and _login_dialog.find_child("CancelGoogleLogin", true, false) == null:
		var cancel := _login_dialog.add_button("CANCEL SIGN-IN", false, "cancel_login")
		cancel.name = "CancelGoogleLogin"
		cancel.pressed.connect(_cancel_sign_in)

func _on_login_status_changed(text: String) -> void:
	if is_instance_valid(_login_dialog) and is_instance_valid(_login_status):
		_login_status.text = text
		_login_status.show()

func _cancel_sign_in() -> void:
	account.cancel_login()
	_on_login_start_failed("Sign-in canceled. You can sign in again or continue as a guest.")

func _on_login_start_failed(text: String) -> void:
	if not is_instance_valid(_login_dialog):
		_notice(text)
		return
	_login_spinner.hide()
	_login_status.text = text
	_login_status.show()
	for button in _login_buttons:
		if not is_instance_valid(button): continue
		button.disabled = bool(button.get_meta("idle_disabled", false))
		button.text = str(button.get_meta("idle_caption", button.text))
	_login_dialog.get_ok_button().disabled = false

func _confirm_purchase(product: String, price: String) -> void:
	price = str(purchases.products.get(product, {}).get("formatted_price", price))
	var confirm := ConfirmationDialog.new()
	confirm.set_meta("custom_heading", true)
	game._prepare_dialog(confirm)
	confirm.title = "GOOGLE PLAY PURCHASE"
	confirm.get_label().hide()
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 12)
	var heading := Label.new()
	heading.text = "GOOGLE PLAY PURCHASE"
	heading.add_theme_font_size_override("font_size", 28)
	content.add_child(heading)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(minf(520, game.get_viewport_rect().size.x * .75), minf(480, game.get_viewport_rect().size.y * .45))
	content.add_child(scroll)
	var body := Label.new()
	body.text = "%d coins for %s.\n\n%sGoogle Play will handle payment and any purchase approval required by your family settings. Coins are added only after payment is confirmed.\n\nCoins belong to the signed-in game account: %s." % [purchases.PRODUCTS[product],price,"Ask your parent or guardian to continue.\n\n" if account.needs_parent_account() else "",account.player_name]
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_font_size_override("font_size", 26)
	scroll.add_child(body)
	confirm.add_child(content)
	confirm.ok_button_text = "CONTINUE TO GOOGLE PLAY"
	confirm.confirmed.connect(func(): purchases.buy(product))
	confirm.confirmed.connect(confirm.queue_free)
	confirm.canceled.connect(confirm.queue_free)
	game.add_child(confirm)
	confirm.popup_centered_clamped(Vector2i(600,760))

func _button(parent: Control,title: String,action: Callable,disabled := false,keep_open := false) -> Button:
	var button := game._make_menu_button(title)
	button.custom_minimum_size = Vector2(0,92)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.add_theme_font_size_override("font_size",34)
	button.disabled = disabled
	if keep_open and title == "SIGN IN WITH GOOGLE":
		button.set_meta("idle_disabled", disabled)
		_login_buttons.append(button)
	button.pressed.connect(func():
		if keep_open:
			if title == "RETRY ONLINE PRICES":
				await preload("res://scripts/ui/ButtonFeedback.gd").run(button, action, "Loading prices…")
				return
			action.call()
			return
		var window := button.get_window()
		window.hide()
		window.queue_free()
		action.call()
	)
	parent.add_child(button)
	return button

func _notice(text: String) -> void:
	if _operation_busy:
		_operation_notice = text
		return
	if is_instance_valid(game):
		game._show_shop_notice(text, "ACCOUNT & COINS")

func _background_notice(text: String) -> void:
	_background_status = text
	if is_instance_valid(game) and is_instance_valid(game._coin_shop) and is_instance_valid(game._coin_shop._layer) and not game._coin_shop._layer.is_queued_for_deletion():
		game._coin_shop.show_message(text)

func _archive_current() -> void:
	DirAccess.make_dir_recursive_absolute("user://profiles")
	var name := "guest" if _owner.is_empty() else _owner
	CampaignProgressStore.write(game._campaign_progress,"user://profiles/%s.cfg" % name)

func _set_owner(owner: String) -> void:
	if _owner != owner and not _owner.is_empty():
		_clear_social_account_state()
	_last_opened_social_code = ""
	_owner = owner
	var saved := ConfigFile.new()
	saved.set_value("profile","owner",owner)
	CampaignProgressStore.write(saved,OWNER_PATH)

func _clear_social_account_state() -> void:
	for path in [SOCIAL_QUEUE_PATH,SOCIAL_CHALLENGE_PATH]:
		for suffix in ["",".bak",".tmp"]:
			if FileAccess.file_exists(path+suffix):
				DirAccess.remove_absolute(path+suffix)

func _on_login_completed(profile: Dictionary) -> void:
	if is_instance_valid(_login_dialog):
		_login_dialog.hide()
		_login_dialog.queue_free()
	_login_dialog = null
	if not _safe_menu():
		_pending_login = profile
		_notice("Signed in. Open Account & Coins from the map to load cloud progress.")
		return
	if profile.get("save") is Dictionary:
		var confirm := ConfirmationDialog.new()
		game._prepare_dialog(confirm)
		confirm.title = "CLOUD PROGRESS FOUND"
		confirm.dialog_text = "Load the progress for this Google account? This device's current progress will be backed up separately."
		confirm.ok_button_text = "LOAD CLOUD SAVE"
		confirm.confirmed.connect(func(): _apply(profile))
		confirm.confirmed.connect(confirm.queue_free)
		confirm.canceled.connect(confirm.queue_free)
		game.add_child(confirm)
		confirm.popup_centered_clamped(Vector2i(520,260))
	else:
		_archive_current()
		_set_owner(account.user_id)
		account.resume_sync()
		_upload()

func _upload() -> void:
	if _owner != account.user_id:
		_notice("Load your Google account's cloud progress first. Your guest progress is backed up separately.")
		return
	if not _begin_operation("Saving cloud progress…"): return
	var result: Dictionary = await account.upload(_snapshot())
	_end_operation()
	if not result.has("error"):
		_notice("Progress saved to your Google account.")

func _confirm_download() -> void:
	var confirm := ConfirmationDialog.new()
	game._prepare_dialog(confirm)
	confirm.title = "LOAD CLOUD PROGRESS"
	confirm.dialog_text = "Replace this device's progress with the latest cloud save? Your current save will be backed up locally."
	confirm.ok_button_text = "LOAD CLOUD SAVE"
	confirm.confirmed.connect(_download)
	confirm.confirmed.connect(confirm.queue_free)
	confirm.canceled.connect(confirm.queue_free)
	game.add_child(confirm)
	confirm.popup_centered_clamped(Vector2i(520,260))

func _download() -> void:
	if not _begin_operation("Loading cloud progress…"): return
	var result: Dictionary = await account.download()
	_end_operation()
	if result.has("error"):
		_notice(str(result.error))
	elif result.get("save") is Dictionary:
		_apply(result)
	else:
		_notice("This account has no cloud progress yet.")

func _apply(profile: Dictionary) -> void:
	_archive_current()
	var save := ConfigFile.new()
	var snapshot: Dictionary = profile.save
	for section in snapshot:
		if snapshot[section] is Dictionary:
			for key in snapshot[section]:
				save.set_value(str(section),str(key),snapshot[section][key])
	if CampaignProgressStore.write(save,Game.CAMPAIGN_PROGRESS_PATH) != OK:
		_notice("Could not load cloud progress. Your existing save is backed up.")
		return
	_set_owner(account.user_id)
	account.applied_download(profile)
	get_tree().reload_current_scene()

func _begin_operation(caption: String) -> bool:
	if _operation_busy: return false
	_operation_busy = true
	_operation_dialog = AcceptDialog.new()
	game._prepare_dialog(_operation_dialog)
	_operation_dialog.title = "ACCOUNT & COINS"
	_operation_dialog.dialog_text = caption
	_operation_dialog.get_ok_button().text = "Please wait…"
	_operation_dialog.get_ok_button().disabled = true
	_operation_dialog.dialog_close_on_escape = false
	game.add_child(_operation_dialog)
	_operation_dialog.popup_centered_clamped(Vector2i(480, 220))
	return true

func _end_operation() -> void:
	_operation_busy = false
	if is_instance_valid(_operation_dialog):
		_operation_dialog.hide()
		_operation_dialog.queue_free()
	_operation_dialog = null
	if not _operation_notice.is_empty():
		var message := _operation_notice
		_operation_notice = ""
		_notice.call_deferred(message)

func _sign_out(delete_account := false) -> void:
	if not _begin_operation("Deleting online account…" if delete_account else "Signing out…"): return
	await account.sign_out(delete_account)
	_end_operation()

func _check_pending_purchases() -> void:
	if not _begin_operation("Checking pending purchases…"): return
	var result: String = await purchases.check_pending()
	_end_operation()
	_notice(result)

func spend_supply(kind: String, expected_price: int, use_earned: bool) -> bool:
	if purchases.busy or account.busy:
		_notice("A purchase or sync is still running. Try again when it finishes.")
		return false
	if _owner != account.user_id or account.conflict:
		_notice("Load your account's cloud save before using purchased coins.")
		return false
	var uploaded: Dictionary = await account.upload(_snapshot())
	if uploaded.has("error"):
		return false
	account.busy = true
	var request_id := Crypto.new().generate_random_bytes(16).hex_encode()
	var result: Dictionary = {}
	# Reuse the request ID after a lost response: the server may have committed
	# the debit already. Retrying must never purchase the same supply twice.
	var request := {"kind":kind,"revision":account.revision,"requestId":request_id,"expectedPrice":expected_price,"useEarned":use_earned}
	for _attempt in 3:
		result = await account.api("/v1/wallet/spend",HTTPClient.METHOD_POST,request,true,12.0)
		if not result.has("error") or int(result.get("status",0)) not in [0,408,425,429,500,502,503,504]:
			break
	account.busy = false
	if result.has("error"):
		# A lost response may hide a successful debit. Stop uploads until a download reconciles it.
		account.conflict = true
		account._save_session()
		_notice(str(result.error) + " Load cloud progress before trying again.")
		return false
	# Persist the authoritative snapshot before acknowledging it. Keep the active
	# board intact: buying a supply must not restart a level or throw away moves.
	var save := ConfigFile.new()
	for section in result.save:
		for key in result.save[section]:
			save.set_value(section,key,result.save[section][key])
	if CampaignProgressStore.write(save,Game.CAMPAIGN_PROGRESS_PATH) != OK:
		account.conflict = true
		account._save_session()
		_notice("Purchase confirmed online. Load cloud progress to recover your supply.")
		return false
	game._progress_transaction = true
	game._campaign_progress = save
	var campaign: Dictionary = result.save.campaign
	game._economy_manager.set_coins(int(campaign.get("coins",0)))
	game._economy_manager.set_lives(int(campaign.get("lives",0)))
	game._economy_manager.set_ethan_count(int(campaign.get("ethan",0)))
	for booster in ["rocket","bomb","thunder"]:
		game._economy_manager.set_booster_count(booster,int(campaign.get("boosters",{}).get(booster,0)))
	game._progress_transaction = false
	account.applied_download(result)
	game._save_inventory_progress()
	return true

func _on_logout() -> void:
	_archive_current()
	var guest := ConfigFile.new()
	if CampaignProgressStore.read(guest,"user://profiles/guest.cfg") != OK:
		guest.clear()
	CampaignProgressStore.write(guest,Game.CAMPAIGN_PROGRESS_PATH)
	_set_owner("")
	get_tree().reload_current_scene()

func _confirm_delete() -> void:
	var confirm := ConfirmationDialog.new()
	game._prepare_dialog(confirm)
	confirm.title = "DELETE ONLINE ACCOUNT?"
	confirm.dialog_text = "Delete your cloud progress and purchased coin balance? Purchase records needed to prevent duplicate credits may be retained. This cannot be undone."
	confirm.ok_button_text = "DELETE ACCOUNT"
	confirm.confirmed.connect(_sign_out.bind(true))
	confirm.confirmed.connect(confirm.queue_free)
	confirm.canceled.connect(confirm.queue_free)
	game.add_child(confirm)
	confirm.popup_centered_clamped(Vector2i(520,300))
