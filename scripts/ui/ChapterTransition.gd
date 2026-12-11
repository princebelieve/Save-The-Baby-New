extends Control
signal continued
var details: Dictionary = {}

func _ready() -> void:
	var has_story_episode := int(details.get("episode_id", 0)) > 0
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	MobileGameUI.background(self)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var paper := MobileGameUI.card(center, Color("#fff4d9"))
	paper.name = "ChapterIntroduction"
	paper.custom_minimum_size.x = minf(660, get_viewport_rect().size.x - 36)
	var content := MobileGameUI.column(paper, 14)
	MobileGameUI.display_label(content, str(details.get("season_title", "THE SEARCH CONTINUES" if has_story_episode else "PUZZLE CAMPAIGN")), 36, MobileGameUI.PURPLE)
	MobileGameUI.display_label(content, ("CHAPTER %d" if has_story_episode else "PUZZLE CHAPTER %d") % int(details.get("chapter_id", 1)), 36)
	MobileGameUI.display_label(content, str(details.get("chapter_title", "A new lead")), 52)
	var art := MobileGameUI.image(content, str(details.get("art", "")), Vector2(560, minf(340, get_viewport_rect().size.y * 0.28)))
	art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	MobileGameUI.display_label(content, "A new place. Another chance to bring Ethan home." if has_story_episode else "New cases are ready. Clear the board and keep your puzzle campaign moving.", 40)
	MobileGameUI.button(content, "Follow the lead" if has_story_episode else "Start this chapter", continued.emit, MobileGameUI.PINK).name = "EnterChapter"
	MobileGameUI.button(content, "Skip introduction", continued.emit, MobileGameUI.PURPLE)
	MobileGameUI.present(paper, "screen_map")
