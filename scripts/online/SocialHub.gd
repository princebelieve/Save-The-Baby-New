extends CanvasLayer
class_name SocialHub

const QUEUE_PATH := "user://social_queue.cfg"
const CHALLENGE_PATH := "user://social_challenge.cfg"
const INCOMING_PATH := "user://social_incoming_challenge.cfg"

var panel: Node
var game: Game
var account: Node
var _root: Control
var _body: VBoxContainer
var _status: Label
var _friend_code_input: LineEdit
var _challenge_code_input: LineEdit
var _social: Dictionary = {}
var _notice := ""
var _busy := false
var initial_challenge_code := ""
var _retry_challenge_code := ""


func configure(account_panel: Node) -> void:
	panel = account_panel
	game = account_panel.game
	account = account_panel.account


func _ready() -> void:
	layer = 28
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	MobileGameUI.background(_root)
	var shade := ColorRect.new()
	shade.color = Color(0.08,0.12,0.2,0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left","right","top","bottom"]:
		margin.add_theme_constant_override("margin_"+side,18)
	_root.add_child(margin)
	var card := MobileGameUI.card(margin,Color("#f7fbff"))
	var column := MobileGameUI.column(card,10)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation",8)
	column.add_child(header)
	MobileGameUI.display_label(header,"FRIENDS & EVENTS",36,Color("#145761")).size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MobileGameUI.button(header,"CLOSE",queue_free,MobileGameUI.PURPLE).custom_minimum_size = Vector2(120,76)
	_status = MobileGameUI.label(column,"Connecting to Friends & Events…",25,MobileGameUI.INK)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(scroll)
	_body = MobileGameUI.column(scroll,12)
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.custom_minimum_size.x = 610
	MobileGameUI.fit_card(card,Vector2(690,1160),24)
	MobileGameUI.present(_root)
	await _refresh()
	var incoming := initial_challenge_code
	if incoming.is_empty():
		incoming = _consume_challenge_link()
	if not incoming.is_empty():
		await _join_challenge(incoming,true)


func _consume_challenge_link() -> String:
	if Engine.has_singleton("SocialBridge"):
		return str(Engine.get_singleton("SocialBridge").consumeChallengeLink())
	return ""


func _sync_cloud() -> Dictionary:
	if not account.signed_in() or panel._owner != account.user_id:
		return {"error":"Load this Google account's cloud progress before using Friends & Events."}
	if account.conflict:
		return {"error":"Resolve the cloud save conflict before using Friends & Events."}
	for _attempt in 30:
		if not account.busy:
			break
		await get_tree().create_timer(0.2).timeout
	if account.busy:
		return {"error":"Cloud sync is still running. Try again in a moment."}
	if not account._pending_save.is_empty():
		var uploaded: Dictionary = await account.upload(panel._snapshot(),false)
		if uploaded.has("error"):
			return {"error":str(uploaded.error)}
	return {}


func _refresh() -> void:
	if _busy:
		return
	_busy = true
	_status.text = "Syncing your case file…"
	var synced := await _sync_cloud()
	if synced.has("error"):
		_notice = str(synced.error)
		_busy = false
		_render()
		return
	await _flush_pending_results()
	var response: Dictionary = await account.api("/v1/social")
	_busy = false
	if response.has("error"):
		_notice = str(response.error)
		_render()
		return
	_social = response
	_render()


func _flush_pending_results() -> void:
	var queue := ConfigFile.new()
	if CampaignProgressStore.read(queue,QUEUE_PATH) == OK:
		var levels: Array = queue.get_value("competition","levels",[])
		var remaining: Array = []
		for item in levels:
			var level_id := int(item.get("level_id",0))
			var result: Dictionary = await account.api("/v1/social/competition/results",HTTPClient.METHOD_POST,{"levelId":level_id})
			if result.has("error"):
				if int(result.get("status",0)) == 429:
					remaining.append(item)
				elif int(result.get("status",0)) == 0 or int(result.get("status",0)) >= 500:
					remaining.append(item)
				else:
					_notice = str(result.error)
		queue.set_value("competition","levels",remaining)
		CampaignProgressStore.write(queue,QUEUE_PATH)
	var challenge := ConfigFile.new()
	if CampaignProgressStore.read(challenge,CHALLENGE_PATH) == OK and bool(challenge.get_value("challenge","result_pending",false)):
		var code := str(challenge.get_value("challenge","code",""))
		var level_id := int(challenge.get_value("challenge","level_id",0))
		var data := {"levelId":level_id,"won":bool(challenge.get_value("challenge","won",false)),"stars":int(challenge.get_value("challenge","stars",0)),"movesRemaining":int(challenge.get_value("challenge","moves_remaining",0))}
		var result: Dictionary = await account.api("/v1/social/challenges/%s/result" % code,HTTPClient.METHOD_POST,data)
		if not result.has("error"):
			challenge.set_value("challenge","result_pending",false)
			CampaignProgressStore.write(challenge,CHALLENGE_PATH)
		elif int(result.get("status",0)) not in [0,408,429] and int(result.get("status",0)) < 500:
			_notice = str(result.error)


func _render() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	_status.text = _notice if not _notice.is_empty() else ("Online and ready." if not _social.is_empty() else "Connect to Friends & Events.")
	if _social.is_empty():
		if not account.configured():
			MobileGameUI.display_label(_body,"Google sign-in is unavailable right now. Your local progress is safe; Friends & Events need an account and an internet connection.",30)
			MobileGameUI.button(_body,"ACCOUNT & PROGRESS",panel.show_account,MobileGameUI.TEAL)
		elif not account.signed_in():
			MobileGameUI.display_label(_body,"Sign in with Google to add friends, exchange lives, challenge a friend on a case and enter the Weekly Rescue Rally. Your local progress remains available as a guest.",30)
			MobileGameUI.button(_body,"SIGN IN WITH GOOGLE",panel.show_account,MobileGameUI.PINK)
		elif panel._owner != account.user_id or account.conflict:
			MobileGameUI.display_label(_body,"Load this Google account's cloud progress before opening Friends & Events. Your current device save will be backed up separately.",30)
			MobileGameUI.button(_body,"ACCOUNT & CLOUD PROGRESS",panel.show_account,MobileGameUI.TEAL)
		else:
			MobileGameUI.display_label(_body,"Your local progress is safe. Connect to refresh friends, life requests, case challenges and rally standings.",30)
		MobileGameUI.button(_body,"CHECK CONNECTION",_refresh,MobileGameUI.PURPLE,"Connecting?")
		return
	_build_friend_code()
	_build_friends()
	_build_lives()
	_build_challenges()
	_build_competition()


func _build_friend_code() -> void:
	_section("YOUR FRIEND CODE")
	var card := MobileGameUI.card(_body,Color("#dff5ef"))
	var column := MobileGameUI.column(card,6)
	MobileGameUI.display_label(column,str(_social.get("friendCode","--------")),48,Color("#145761"))
	MobileGameUI.label(column,"Share this code only with people you want to add.",23)
	MobileGameUI.button(column,"SHARE FRIEND CODE",_share_friend_code,MobileGameUI.TEAL)
	_section("ADD A FRIEND")
	_friend_code_input = _line_edit(_body,"Enter their 8 character code")
	MobileGameUI.button(_body,"SEND FRIEND REQUEST",_request_friend,MobileGameUI.PURPLE,"Sending…")
	for item in _social.get("incomingFriends",[]):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",8)
		_body.add_child(row)
		MobileGameUI.label(row,"Request from %s" % str(item.friendCode),23).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		MobileGameUI.button(row,"ACCEPT",_respond_friend.bind(str(item.friendCode),true),MobileGameUI.TEAL).custom_minimum_size = Vector2(150,76)
		MobileGameUI.button(row,"DECLINE",_respond_friend.bind(str(item.friendCode),false),MobileGameUI.PURPLE).custom_minimum_size = Vector2(150,76)
	for item in _social.get("outgoingFriends",[]):
		MobileGameUI.label(_body,"Friend request sent to %s" % str(item.friendCode),23)
	if _social.get("friends",[]).is_empty() and _social.get("incomingFriends",[]).is_empty():
		MobileGameUI.label(_body,"Add a friend by exchanging codes. Requests must be accepted before either player can ask for a life.",23)


func _build_friends() -> void:
	_section("YOUR FRIENDS")
	var friends: Array = _social.get("friends",[])
	if friends.is_empty():
		MobileGameUI.label(_body,"Accepted friends will appear here.",23)
		return
	for friend in friends:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",8)
		_body.add_child(row)
		MobileGameUI.display_label(row,str(friend.friendCode),27,MobileGameUI.INK).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		MobileGameUI.button(row,"ASK FOR LIFE",_request_life.bind(str(friend.friendCode)),MobileGameUI.PINK).custom_minimum_size = Vector2(210,76)


func _build_lives() -> void:
	_section("LIFE REQUESTS & GIFTS")
	for item in _social.get("incomingLifeRequests",[]):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",8)
		_body.add_child(row)
		MobileGameUI.label(row,"%s needs a life" % str(item.friendCode),23).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		MobileGameUI.button(row,"SEND 1 LIFE",_gift_life.bind(str(item.id)),MobileGameUI.PINK).custom_minimum_size = Vector2(220,76)
	for item in _social.get("lifeGifts",[]):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation",8)
		_body.add_child(row)
		MobileGameUI.label(row,"1 life from %s" % str(item.friendCode),23).size_flags_horizontal = Control.SIZE_EXPAND_FILL
		MobileGameUI.button(row,"CLAIM",_claim_life.bind(str(item.id)),MobileGameUI.TEAL).custom_minimum_size = Vector2(150,76)
	for item in _social.get("outgoingLifeRequests",[]):
		MobileGameUI.label(_body,"Life request to %s: %s" % [str(item.friendCode),str(item.status)],22)
	for item in _social.get("sentLifeGifts",[]):
		MobileGameUI.label(_body,"Life gift sent to %s" % str(item.friendCode),22)
	if _social.get("incomingLifeRequests",[]).is_empty() and _social.get("lifeGifts",[]).is_empty() and _social.get("outgoingLifeRequests",[]).is_empty():
		MobileGameUI.label(_body,"Request one life from each friend per day. Gifts stay in your inbox until you have room to claim one.",23)


func _build_challenges() -> void:
	_section("FRIEND CASE CHALLENGES")
	if not _retry_challenge_code.is_empty():
		MobileGameUI.label(_body,"Your invite is saved. Reconnect to join it.",23)
		MobileGameUI.button(_body,"RETRY JOINING INVITE",_retry_join_challenge,MobileGameUI.PINK,"Joining…")
	var active: Dictionary = panel.load_social_challenge()
	if not active.is_empty():
		if bool(active.get("result_pending",false)):
			MobileGameUI.label(_body,"Your case result is saved here. It will be sent when the connection returns.",24)
		elif bool(active.get("playing",false)):
			MobileGameUI.label(_body,"Challenge case %d is in progress. Finish the case to record your result." % int(active.level_id),24)
		else:
			MobileGameUI.button(_body,"PLAY CHALLENGE CASE %d" % int(active.level_id),_play_active_challenge,MobileGameUI.PINK)
	var level := maxi(1,int(game._highest_unlocked_level))
	MobileGameUI.label(_body,"Challenge a friend to case %d. Both players need to have unlocked the case." % level,24)
	MobileGameUI.button(_body,"CREATE CASE %d INVITE" % level,_create_challenge,MobileGameUI.PURPLE,"Creating…")
	_challenge_code_input = _line_edit(_body,"Paste a friend's challenge code")
	MobileGameUI.button(_body,"JOIN CHALLENGE",_join_challenge_from_field,MobileGameUI.TEAL,"Joining…")
	for challenge in _social.get("challenges",[]):
		var player_code := str(_social.get("friendCode",""))
		var my_result: Variant = challenge.results.get("creator") if challenge.creatorCode == player_code else challenge.results.get("opponent")
		var opponent: Variant = challenge.results.get("opponent") if challenge.creatorCode == player_code else challenge.results.get("creator")
		var label := "Case %d · waiting for a friend" % int(challenge.levelId)
		if my_result != null and opponent != null:
			label = "Case %d · %d vs %d points" % [int(challenge.levelId),int(my_result.score),int(opponent.score)]
		elif my_result != null:
			label = "Case %d · your result saved; waiting for the other player" % int(challenge.levelId)
		MobileGameUI.label(_body,label,23)
		MobileGameUI.button(_body,"SHARE CASE %d INVITE" % int(challenge.levelId),_share_challenge.bind(str(challenge.code),int(challenge.levelId)),MobileGameUI.TEAL)
	if _social.get("challenges",[]).is_empty():
		MobileGameUI.label(_body,"Each invite points to one campaign board. There is no chat, payment, or cash prize.",23)


func _build_competition() -> void:
	_section("WEEKLY RESCUE RALLY")
	var competition: Dictionary = _social.get("competition",{})
	var current: Dictionary = competition.get("current",{})
	var starts := Time.get_datetime_string_from_unix_time(int(current.get("startsAt",0)),true)
	var ends := Time.get_datetime_string_from_unix_time(int(current.get("endsAt",0)),true)
	MobileGameUI.label(_body,"Clear cases Monday–Sunday UTC to enter. Each case counts once and adds its saved high score to your rally points. Up to 3 entries each day.",24)
	MobileGameUI.label(_body,"This week: %d points · rank %s\n%s to %s UTC" % [int(current.get("points",0)),str(current.get("rank",0)) if int(current.get("rank",0))>0 else "—",starts,ends],25,MobileGameUI.PURPLE)
	for entry in current.get("entries",[]):
		MobileGameUI.label(_body,"%02d  %s   %d points" % [int(entry.rank),str(entry.player),int(entry.points)],23)
	var past_events: Array = competition.get("pastEvents",[])
	if past_events.is_empty():
		MobileGameUI.label(_body,"No rally entries are saved for you yet. The top three can claim virtual coins after each event closes.",23)
	for event in past_events:
		MobileGameUI.label(_body,"Rally %s · rank %d · %d points · %d coins" % [str(event.id).trim_prefix("rally-"),int(event.rank),int(event.points),int(event.prize)],23)
		if int(event.prize)>0 and not bool(event.prizeClaimed):
			MobileGameUI.button(_body,"CLAIM %d COINS" % int(event.prize),_claim_rally.bind(str(event.id)),MobileGameUI.PINK)
	MobileGameUI.button(_body,"REFRESH STANDINGS",_refresh,MobileGameUI.PURPLE,"Refreshing…")


func _section(title: String) -> void:
	var rule := HSeparator.new()
	_body.add_child(rule)
	MobileGameUI.display_label(_body,title,29,Color("#145761"))


func _line_edit(parent: Control, placeholder: String) -> LineEdit:
	var field := LineEdit.new()
	field.placeholder_text = placeholder
	field.custom_minimum_size.y = 78
	field.add_theme_font_size_override("font_size",28)
	field.add_theme_font_override("font",MobileGameUI.DISPLAY_FONT)
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(field)
	return field


func _share_text(title: String, text: String) -> void:
	if Engine.has_singleton("SocialBridge"):
		Engine.get_singleton("SocialBridge").shareText(title,text)
	else:
		DisplayServer.clipboard_set(text)
		_notice = "Invite copied. Paste it into a message to your friend."
		_status.text = _notice


func _share_friend_code() -> void:
	var code := str(_social.get("friendCode",""))
	_share_text("Save The Baby friend code","My Save The Baby friend code is %s. Add me in Friends & Events." % code)


func _request_friend() -> void:
	var code := _friend_code_input.text.strip_edges().to_upper().replace(" ","")
	await _post("/v1/social/friends/request",{"friendCode":code},"Friend request sent.")


func _respond_friend(code: String, accept: bool) -> void:
	await _post("/v1/social/friends/respond",{"friendCode":code,"accept":accept},"Friend request updated.")


func _request_life(code: String) -> void:
	await _post("/v1/social/life-requests",{"friendCode":code},"Life request sent.")


func _gift_life(id: String) -> void:
	await _post("/v1/social/life-requests/%s/gift" % id,{},"One life is waiting in your friend's gift inbox.")


func _claim_life(id: String) -> void:
	if _busy:
		return
	_busy = true
	var synced := await _sync_cloud()
	if synced.has("error"):
		_busy = false
		_notice = str(synced.error)
		_render()
		return
	var result: Dictionary = await account.api("/v1/social/life-gifts/%s/claim" % id,HTTPClient.METHOD_POST,{})
	_busy = false
	if result.has("error"):
		_notice = str(result.error)
		await _refresh()
		return
	panel._apply(result)
	queue_free()


func _create_challenge() -> void:
	if _busy:
		return
	_busy = true
	var synced := await _sync_cloud()
	if synced.has("error"):
		_busy = false
		_notice = str(synced.error)
		_render()
		return
	var level := maxi(1,int(game._highest_unlocked_level))
	var result: Dictionary = await account.api("/v1/social/challenges",HTTPClient.METHOD_POST,{"levelId":level})
	_busy = false
	if result.has("error"):
		_notice = str(result.error)
		_render()
		return
	panel.store_social_challenge(str(result.code),level,"creator")
	_notice = "Invite ready. Share the link and play the same case."
	await _refresh()
	_share_challenge(str(result.code),level)


func _share_challenge(code: String, level_id: int) -> void:
	var url := str(account.base_url).trim_suffix("/") + "/challenge/" + code
	_share_text("Save The Baby case %d challenge" % level_id,"Join my Save The Baby challenge on case %d: %s" % [level_id,url])


func _join_challenge_from_field() -> void:
	await _join_challenge(_challenge_code_input.text.strip_edges(),false)


func _join_challenge(code: String, from_link := false) -> void:
	if _busy:
		return
	code = code.trim_prefix("savethebaby://challenge/").trim_prefix(str(account.base_url).trim_suffix("/")+"/challenge/").strip_edges()
	if code.contains("/") or code.contains("?"):
		code = code.get_file()
	_busy = true
	var synced := await _sync_cloud()
	if synced.has("error"):
		_busy = false
		_notice = str(synced.error)
		_render()
		return
	var result: Dictionary = await account.api("/v1/social/challenges/join",HTTPClient.METHOD_POST,{"code":code})
	_busy = false
	if result.has("error"):
		_notice = str(result.error)
		if from_link and (int(result.get("status",0)) == 0 or int(result.get("status",0)) >= 500):
			_retry_challenge_code = code
		if from_link and int(result.get("status",0)) > 0 and int(result.get("status",0)) < 500:
			_clear_incoming_challenge()
			_retry_challenge_code = ""
		await _refresh()
		return
	panel.store_social_challenge(code,int(result.levelId),"opponent")
	if from_link:
		_clear_incoming_challenge()
	_retry_challenge_code = ""
	_notice = "Challenge joined. Open case %d when you are ready." % int(result.levelId)
	await _refresh()


func _retry_join_challenge() -> void:
	await _join_challenge(_retry_challenge_code,true)


func _clear_incoming_challenge() -> void:
	for suffix in ["",".bak",".tmp"]:
		if FileAccess.file_exists(INCOMING_PATH+suffix):
			DirAccess.remove_absolute(INCOMING_PATH+suffix)


func _play_active_challenge() -> void:
	var active: Dictionary = panel.load_social_challenge()
	var level_id := int(active.get("level_id",0))
	if level_id < 1:
		return
	var scene_tree := get_tree()
	var current_game := game
	var route := str(game._current_route_id)
	if route.is_empty():
		route = "alone"
	panel.set_social_challenge_playing()
	queue_free()
	if not is_instance_valid(current_game._campaign_layer):
		current_game._show_campaign_map(route)
	await scene_tree.process_frame
	current_game._on_campaign_level_selected(level_id,route)


func _claim_rally(event_id: String) -> void:
	if _busy:
		return
	_busy = true
	var result: Dictionary = await account.api("/v1/social/competition/claim",HTTPClient.METHOD_POST,{"eventId":event_id})
	_busy = false
	if result.has("error"):
		_notice = str(result.error)
	else:
		account.accept_profile(result)
		_notice = "Claimed %d virtual coins for rally rank %d." % [int(result.get("prize",0)),int(result.get("rank",0))]
	await _refresh()


func _post(path: String, data: Dictionary, success: String) -> void:
	if _busy:
		return
	_busy = true
	var result: Dictionary = await account.api(path,HTTPClient.METHOD_POST,data)
	_busy = false
	_notice = str(result.error) if result.has("error") else success
	await _refresh()
