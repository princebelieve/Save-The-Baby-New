extends CanvasLayer
class_name FeatureSpotlight

signal action_requested(action: String, key: String)
signal dismissed(key: String)

var opportunity: Dictionary = {}
var _root: Control
var _closing := false


func configure(data: Dictionary) -> void:
	opportunity = data.duplicate(true)


func _ready() -> void:
	layer = 26
	process_mode = Node.PROCESS_MODE_ALWAYS
	var viewport_size := get_viewport().get_visible_rect().size
	var root := Control.new()
	_root = root
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var shade := ColorRect.new()
	shade.color = Color(0.035, 0.055, 0.12, 0.82)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(center)
	var frame := PanelContainer.new()
	frame.name = "FeatureSpotlightFrame"
	frame.custom_minimum_size = Vector2(minf(650.0, viewport_size.x - 34.0), minf(980.0, viewport_size.y - 44.0))
	var frame_style := StyleBoxFlat.new()
	frame_style.bg_color = Color("#fff2d8")
	frame_style.border_color = Color("#f3be57")
	frame_style.set_border_width_all(6)
	frame_style.set_corner_radius_all(42)
	frame_style.set_content_margin_all(22)
	frame_style.shadow_color = Color(0.02, 0.025, 0.08, 0.50)
	frame_style.shadow_size = 18
	frame_style.shadow_offset = Vector2(0, 10)
	frame.add_theme_stylebox_override("panel", frame_style)
	center.add_child(frame)
	MobileGameUI.fit_card(frame, Vector2(650, 980), 44)
	var content := MobileGameUI.column(frame, 12)
	var top := HBoxContainer.new()
	top.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_child(top)
	var eyebrow := MobileGameUI.display_label(top, str(opportunity.get("eyebrow", "CASE DESK")), 23, Color("#7350b5"))
	eyebrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var close := MobileGameUI.button(top, "×", _dismiss, MobileGameUI.PURPLE)
	close.name = "CloseFeatureSpotlight"
	close.mouse_filter = Control.MOUSE_FILTER_STOP
	close.process_mode = Node.PROCESS_MODE_ALWAYS
	close.custom_minimum_size = Vector2(70, 66)
	close.add_theme_font_size_override("font_size", 42)
	var hero := PanelContainer.new()
	hero.name = "FeatureHero"
	hero.custom_minimum_size.y = minf(240.0, viewport_size.y * 0.21)
	var hero_style := StyleBoxFlat.new()
	hero_style.bg_color = Color("#d9eef0")
	hero_style.border_color = Color("#83cbd0")
	hero_style.set_border_width_all(3)
	hero_style.set_corner_radius_all(32)
	hero_style.set_content_margin_all(14)
	hero.add_theme_stylebox_override("panel", hero_style)
	content.add_child(hero)
	var art_center := CenterContainer.new()
	hero.add_child(art_center)
	var art := TextureRect.new()
	art.texture = ResourceManager.load_texture(str(opportunity.get("art", "res://assets/sprites/characters/david_portrait_v2.png")))
	art.custom_minimum_size = Vector2(200, 200)
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art_center.add_child(art)
	var title := MobileGameUI.display_label(content, str(opportunity.get("title", "A NEW CASE OPPORTUNITY")), 42, Color("#49304e"))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var copy := MobileGameUI.display_label(content, str(opportunity.get("copy", "")), 27, MobileGameUI.INK)
	copy.custom_minimum_size.y = 108
	copy.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	copy.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var stamp_total := int(opportunity.get("stamp_total", 0))
	if stamp_total > 0:
		var stamp_row := HBoxContainer.new()
		stamp_row.alignment = BoxContainer.ALIGNMENT_CENTER
		stamp_row.add_theme_constant_override("separation", 6)
		content.add_child(stamp_row)
		for stamp_index in stamp_total:
			var complete := stamp_index < int(opportunity.get("stamp_progress", 0))
			var stamp := PanelContainer.new()
			stamp.custom_minimum_size = Vector2(48, 48)
			var stamp_style := MobileGameUI.style(Color("#38a99d") if complete else Color("#e7dff0"), 14)
			stamp_style.set_content_margin_all(4)
			stamp.add_theme_stylebox_override("panel", stamp_style)
			stamp_row.add_child(stamp)
			MobileGameUI.display_label(stamp, "✓" if complete else str(stamp_index + 1), 28, Color.WHITE if complete else MobileGameUI.INK)
	if opportunity.has("life_count"):
		var lives := HBoxContainer.new()
		lives.alignment = BoxContainer.ALIGNMENT_CENTER
		lives.add_theme_constant_override("separation", 10)
		content.add_child(lives)
		MobileGameUI.image(lives, "res://assets/sprites/ui/icons/life_icon.png", Vector2(48, 48))
		MobileGameUI.display_label(lives, "%d / 5 lives" % int(opportunity.life_count), 25, MobileGameUI.PURPLE)
		var seconds := int(opportunity.get("life_seconds", 0))
		if seconds > 0:
			MobileGameUI.display_label(content, "Next life in %d:%02d" % [seconds / 60, seconds % 60], 23, Color("#6c6579"))
	var rewards: Array = opportunity.get("rewards", [])
	if not rewards.is_empty():
		var reward_row := HBoxContainer.new()
		reward_row.alignment = BoxContainer.ALIGNMENT_CENTER
		reward_row.add_theme_constant_override("separation", 20)
		content.add_child(reward_row)
		for reward in rewards:
			var reward_kind := str(reward.get("kind", "coins"))
			var reward_item := HBoxContainer.new()
			reward_item.alignment = BoxContainer.ALIGNMENT_CENTER
			reward_item.add_theme_constant_override("separation", 6)
			reward_row.add_child(reward_item)
			var icon_path := "res://assets/sprites/ui/icons/coins_icon.png"
			if reward_kind in ["rocket", "bomb", "thunder"]: icon_path = "res://assets/sprites/powerups/%s_powerup_icon.jpeg" % reward_kind
			elif reward_kind == "life": icon_path = "res://assets/sprites/ui/icons/life_icon.png"
			MobileGameUI.image(reward_item, icon_path, Vector2(58, 58))
			MobileGameUI.display_label(reward_item, "%s %s" % [str(reward.get("amount", 1)), reward_kind.capitalize()], 26, MobileGameUI.PURPLE)
	var action := MobileGameUI.button(content, str(opportunity.get("button", "CONTINUE")), func():
		_choose_action(str(opportunity.get("action", "")))
	, MobileGameUI.PINK)
	action.name = "FeatureSpotlightAction"
	action.mouse_filter = Control.MOUSE_FILTER_STOP
	action.process_mode = Node.PROCESS_MODE_ALWAYS
	action.custom_minimum_size.y = 86
	action.add_theme_font_size_override("font_size", 30)
	if opportunity.has("secondary_button"):
		var secondary := MobileGameUI.button(content, str(opportunity.get("secondary_button", "")), func():
			_choose_action(str(opportunity.get("secondary_action", "")))
		, MobileGameUI.TEAL)
		secondary.custom_minimum_size.y = 70
		secondary.mouse_filter = Control.MOUSE_FILTER_STOP
		secondary.process_mode = Node.PROCESS_MODE_ALWAYS
		secondary.add_theme_font_size_override("font_size", 26)
	var note := MobileGameUI.label(content, "You can return to the case map whenever you're ready.", 20, Color("#6c6579"))
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_set_decorative_controls_to_ignore(root)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	MobileGameUI.present(root)
	var entrance := create_tween().set_parallel(true)
	root.scale = Vector2(0.94, 0.94)
	root.pivot_offset = get_viewport().get_visible_rect().size * 0.5
	entrance.tween_property(root, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _dismiss() -> void:
	if _closing:
		return
	_close_screen()
	var key := str(opportunity.get("key", ""))
	var exit := _root.create_tween().set_parallel(true)
	exit.tween_property(_root, "modulate:a", 0.0, 0.16)
	exit.tween_property(_root, "scale", Vector2(0.96, 0.96), 0.16)
	exit.finished.connect(func():
		dismissed.emit(key)
	)


func _choose_action(action: String) -> void:
	if _closing:
		return
	_close_screen()
	var key := str(opportunity.get("key", ""))
	var exit := _root.create_tween().set_parallel(true)
	exit.tween_property(_root, "modulate:a", 0.0, 0.16)
	exit.tween_property(_root, "scale", Vector2(0.96, 0.96), 0.16)
	exit.finished.connect(func():
		action_requested.emit(action, key)
	)


func _close_screen() -> void:
	_closing = true
	SignalBus.play_sfx.emit("case_close")


func _set_decorative_controls_to_ignore(node: Node) -> void:
	for child in node.get_children():
		if child is Control and not child is BaseButton:
			child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_set_decorative_controls_to_ignore(child)
