extends RefCounted
class_name FeatureOpportunities

## Selects the most useful existing action for the player's current state.
## Each opportunity is tied to state (day, reward key, life count or level),
## so dismissing one does not suppress a different or newly relevant offer.
static func next(progress: ConfigFile, lives: int, seconds_to_life: int, now: int, signed_in: bool, highest_level: int) -> Dictionary:
	var snoozed: Dictionary = progress.get_value("feature_opportunities", "snoozed_until", {})
	var candidates: Array[Dictionary] = []
	var active_restoration := DailyActivities.active_attempt(progress, now)
	if not active_restoration.is_empty():
		var active_slot := int(active_restoration.get("slot", -1))
		var minutes_left := maxi(1, int(ceil(float(int(active_restoration.get("deadline", now)) - now) / 60.0)))
		candidates.append({"priority": 120, "key": "restoration-active:%d" % active_slot, "eyebrow": "TIME LEFT: %d MIN" % minutes_left, "title": "FINISH RESTORING THE EVIDENCE", "copy": "Your timed puzzle is still in progress. Return to the image now to complete it and collect the coins and booster.", "button": "RESUME CHALLENGE", "action": "restoration", "art": str(active_restoration.get("portrait", "res://assets/sprites/characters/amara_and_ethan_portrait.jpeg")), "rewards": [{"kind": "coins", "amount": int(active_restoration.get("coins", 15))}, {"kind": str(active_restoration.get("booster", "rocket")), "amount": 1}]})
	var restoration := DailyActivities.earned_offer(progress, now)
	if not restoration.is_empty():
		var slot := int(restoration.get("slot", -1))
		candidates.append({"priority": 110, "key": "restoration:%d" % slot, "eyebrow": "CHALLENGE EARNED AFTER CASE %03d" % int(restoration.get("case", 0)), "title": "RESTORE THE EVIDENCE", "copy": "Put the image back together before this challenge expires. Finish the timed puzzle to earn coins and a booster for your next case.", "button": "START RESTORATION", "action": "restoration", "art": "res://assets/sprites/characters/amara_and_ethan_portrait.jpeg", "rewards": [{"kind": "coins", "amount": int(DailyActivities.settings().get("portrait_coins", 15))}, {"kind": str(restoration.get("booster", "rocket")), "amount": 1}]})
	var pending: Dictionary = progress.get_value("daily", "supply_rewards", {})
	var pending_keys := pending.keys()
	pending_keys.sort()
	if not pending_keys.is_empty():
		var key := str(pending_keys[0])
		var reward: Dictionary = pending[key]
		candidates.append({"priority": 100, "key": "objective:%s" % key, "eyebrow": "FIELD OBJECTIVE COMPLETE", "title": "YOUR REWARD IS READY", "copy": "You earned this supply by completing a daily objective. Claim it from the case desk before you start the next level.", "button": "CLAIM " + str(reward.get("kind", "supply")).to_upper(), "action": "goals", "art": "res://assets/sprites/powerups/%s_powerup_icon.jpeg" % str(reward.get("kind", "rocket")), "rewards": [{"kind": str(reward.get("kind", "rocket")), "amount": 1}]})
	var today := DailyActivities.day_at(now)
	var streak := int(progress.get_value("daily", "streak", 0))
	var last_stamp := int(progress.get_value("daily", "last_day", -1))
	if last_stamp != today:
		var next_stamp := streak + 1
		candidates.append({"priority": 65, "key": "daily:%d" % today, "eyebrow": "DAILY CASE · STAMP %d OF 7" % (posmod(next_stamp - 1, 7) + 1), "title": "KEEP THE CASE GOING TODAY", "copy": "Win one case today to earn your next daily stamp.%s" % (" You are on a %d-day streak." % streak if streak > 0 else " Start your streak with today's case."), "button": "PLAY TODAY'S CASE", "secondary_button": "VIEW STREAK REWARDS", "action": "play_case", "secondary_action": "daily", "art": "res://assets/sprites/characters/david_portrait_v2.png", "rewards": [{"kind": "coins", "amount": int(DailyActivities.settings().streak_coins[posmod(streak, DailyActivities.settings().streak_coins.size())])}], "stamp_progress": posmod(streak, 7), "stamp_total": 7})
	var week := int(floor(float(today + 3) / 7))
	var weekly_count := int(progress.get_value("daily", "weekly_count", 0)) if int(progress.get_value("daily", "week", -1)) == week else 0
	var weekly_goal := int(DailyActivities.settings().get("weekly_days", 5))
	if weekly_count > 0 and weekly_count < weekly_goal:
		candidates.append({"priority": 55, "key": "weekly:%d:%d" % [week, weekly_count], "eyebrow": "WEEKLY STREAK BONUS", "title": "%d OF %d DAILY STAMPS" % [weekly_count, weekly_goal], "copy": "Earn %d more daily stamp%s this week to collect the %d-coin bonus." % [weekly_goal - weekly_count, "" if weekly_goal - weekly_count == 1 else "s", int(DailyActivities.settings().get("weekly_coins", 0))], "button": "VIEW STREAK CARD", "action": "daily", "art": "res://assets/sprites/ui/icons/coins_icon.png", "rewards": [{"kind": "coins", "amount": int(DailyActivities.settings().get("weekly_coins", 0))}], "stamp_progress": weekly_count, "stamp_total": weekly_goal})
	if lives <= 1:
		if not signed_in:
			candidates.append({"priority": 105, "key": "friends:lives:%d" % lives, "eyebrow": "A WAY TO KEEP PLAYING", "title": "ASK A FRIEND FOR A LIFE", "copy": "Sign in with Google to add friends and request a life. Friends can also challenge you on the same case and enter the Weekly Rescue Rally. Your local game continues while you connect.", "button": "CONNECT WITH FRIENDS", "secondary_button": "VIEW LIFE OPTIONS", "action": "friends", "secondary_action": "lives", "art": "res://assets/sprites/ui/icons/nav_friends.svg", "life_count": lives, "life_seconds": seconds_to_life})
		else:
			candidates.append({"priority": 105, "key": "friends:lives:%d" % lives, "eyebrow": "A WAY TO KEEP PLAYING", "title": "ASK A FRIEND FOR A LIFE", "copy": "Ask an accepted friend for a life, or see the Shop options. Your friends can also challenge you on the same case and join the Weekly Rescue Rally.", "button": "ASK FRIENDS", "secondary_button": "VIEW LIFE OPTIONS", "action": "friends", "secondary_action": "lives", "art": "res://assets/sprites/ui/icons/nav_friends.svg", "life_count": lives, "life_seconds": seconds_to_life})
	elif not signed_in and highest_level >= 5:
		var milestone := int(floor(float(highest_level) / 5.0)) * 5
		candidates.append({"priority": 75, "key": "friends:milestone:%d" % milestone, "eyebrow": "FRIENDS & WEEKLY RESCUE RALLY", "title": "BRING YOUR FRIENDS INTO THE SEARCH", "copy": "Sign in with Google to add friends, exchange lives, challenge a friend on the same case and enter the Weekly Rescue Rally. Your current guest progress stays on this device while you connect.", "button": "SEE FRIEND FEATURES", "action": "friends", "art": "res://assets/sprites/ui/icons/nav_friends.svg", "rewards": []})
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a.priority) > int(b.priority))
	for candidate in candidates:
		if int(snoozed.get(str(candidate.key), 0)) <= now:
			return candidate
	return {}


static func snooze(progress: ConfigFile, key: String, now: int) -> void:
	var snoozed: Dictionary = progress.get_value("feature_opportunities", "snoozed_until", {})
	for old_key in snoozed.keys():
		if int(snoozed[old_key]) <= now:
			snoozed.erase(old_key)
	snoozed[key] = now + (12 * 3600 if key.begins_with("daily:") else 3 * 3600)
	progress.set_value("feature_opportunities", "snoozed_until", snoozed)
