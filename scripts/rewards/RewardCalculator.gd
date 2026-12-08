extends Node
class_name RewardCalculator

# =========================================================
# PURPOSE
# Calculates rewards earned from gameplay.
# Uses RewardTable for reward definitions.
# Validates rewards before returning them.
# Performs no UI, economy, save, or gameplay progression.
# =========================================================


# =========================================================
# INTERNAL DEPENDENCIES
# =========================================================

var _reward_table: RewardTable
var _validator: RewardValidator


# =========================================================
# INITIALIZATION
# =========================================================

func initialize() -> void:
	_reward_table = RewardTable.new()
	add_child(_reward_table)
	_reward_table.initialize()

	_validator = RewardValidator.new()
	add_child(_validator)
	_validator.initialize()


# =========================================================
# LEVEL REWARDS
# =========================================================

func calculate_level_rewards(result) -> Array:
	if result == null:
		return []

	var level := _extract_level(result)

	var rewards = _reward_table.get_level_rewards(level)

	return calculate_reward_set("level", rewards)


func calculate_bonus_rewards(result) -> Array:
	if result == null:
		return []

	var rewards = _reward_table.get_bonus_rewards()

	return calculate_reward_set("bonus", rewards)


func calculate_special_move_rewards(kind: String, created_count: int, owned: int = 0) -> Array:
	var definition := _reward_table.get_special_move_config()
	var rewards: Array[Dictionary] = []
	var coin_amount := maxi(0, int(definition.get("coins_per_creation", 0)))
	if coin_amount > 0:
		rewards.append({"type": Constants.RewardType.COINS, "amount": coin_amount})
	var milestone := maxi(0, int(definition.get("booster_every", 0)))
	if milestone > 0 and created_count > 0 and created_count % milestone == 0:
		if owned >= int(definition.get("milestone_stock_limit", 2147483647)):
			var stocked_coins := maxi(0, int(definition.get("stocked_milestone_coins", 0)))
			if stocked_coins > 0:
				rewards.append({"type": Constants.RewardType.COINS, "amount": stocked_coins})
		else:
			rewards.append({
				"type": Constants.RewardType.BOOSTER,
				"booster": kind,
				"amount": maxi(1, int(definition.get("milestone_booster_amount", 1)))
			})
	return calculate_reward_set("special_move", rewards)


func get_special_move_milestone() -> int:
	return maxi(0, int(_reward_table.get_special_move_config().get("booster_every", 0)))


# =========================================================
# STORY
# =========================================================

func calculate_story_rewards(story_id) -> Array:
	if story_id == null:
		return []

	var rewards = _reward_table.get_story_reward(story_id)

	return calculate_reward_set("story", rewards)


# =========================================================
# DAILY
# =========================================================

func calculate_daily_reward() -> Array:
	var rewards = _reward_table.get_daily_reward()

	return calculate_reward_set("daily", rewards)


# =========================================================
# CHESTS
# =========================================================

func calculate_chest_reward(chest_id) -> Array:
	if chest_id == null:
		return []

	var rewards = _reward_table.get_chest_reward(chest_id)

	return calculate_reward_set("chest", rewards)


# =========================================================
# GENERIC
# =========================================================

func calculate_reward_set(type: String, data) -> Array:
	if data == null:
		return []

	var rewards: Array = []

	match typeof(data):
		TYPE_ARRAY:
			rewards = data.duplicate(true)

		TYPE_DICTIONARY:
			rewards.append(data.duplicate(true))

		_:
			return []

	# Godot's JSON reader represents numbers as floats. Normalize whole-number
	# enum IDs and counts before the integer-only reward validator/distributor.
	for reward in rewards:
		if reward is not Dictionary:
			continue
		for field in ["type", "amount"]:
			var value: Variant = reward.get(field)
			if value is float and is_finite(value) and value == floor(value):
				reward[field] = int(value)
	if not _validator.validate_reward_list(rewards):
		return []
	return rewards


# =========================================================
# INTERNAL HELPERS
# =========================================================

func _extract_level(result) -> int:
	if result == null:
		return 0

	if typeof(result) == TYPE_DICTIONARY:
		return int(result.get("level", 0))

	if result.has_method("get_level"):
		return int(result.get_level())

	if "level" in result:
		return int(result.level)

	return 0
