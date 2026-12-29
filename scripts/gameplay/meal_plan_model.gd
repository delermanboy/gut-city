class_name MealPlanModel
extends RefCounted
## 配餐玩法逻辑（纯数据，不依赖场景树），供 MealPlan.tscn 与 headless 自检共用。
## 规则全部来自章节 JSON 的 gameplay.<id>.rules / targets，不在这里写死数值。

var cfg: Dictionary = {}
var cards: Dictionary = {}
var deck: Array[String] = []
var deck_pool: Array[String] = []

var rounds_total := 3
var hand_size := 3
var picks_per_round := 2
var rule_scfa_per_fiber := 3
var rule_diversity_gain := 2
var rule_diversity_loss := 3
var target_scfa := 0

var round_index := 0
var scfa := 0
var diversity := 0
var hand: Array[String] = []
var picks: Array[String] = []
## 本局全部投料记录（跨回合），colony_summary() 用它算「谁上工」
var picked_history: Array[String] = []

var rng := RandomNumberGenerator.new()


func setup(gameplay_cfg: Dictionary, food_cards: Dictionary, seed_value: int = -1) -> void:
	cfg = gameplay_cfg
	cards = food_cards
	rounds_total = int(cfg.get("rounds", 3))
	hand_size = int(cfg.get("hand_size", 3))
	picks_per_round = int(cfg.get("picks_per_round", 2))
	var rules: Dictionary = cfg.get("rules", {})
	rule_scfa_per_fiber = int(rules.get("scfa_per_fiber", 3))
	rule_diversity_gain = int(rules.get("diversity_gain_per_distinct_fiber_source", 2))
	rule_diversity_loss = int(rules.get("diversity_loss_per_fat_round", 3))
	var targets: Dictionary = cfg.get("targets", {})
	target_scfa = int(targets.get("scfa_min", 0))
	deck.clear()
	for card_id in cfg.get("deck", []):
		deck.append(str(card_id))
	deck_pool = deck.duplicate()
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	round_index = 0
	scfa = 0
	diversity = 0
	start_round()


func start_round() -> void:
	hand.clear()
	picks.clear()
	var guard := 0
	while hand.size() < hand_size and guard < 200:
		guard += 1
		if deck_pool.is_empty():
			if deck.is_empty():
				break
			deck_pool = deck.duplicate()
			_shuffle()
		# 同一手牌内不放重复卡（BUG-003）：优先抽本手牌里还没有的卡，
		# 池里实在没有别的卡时才允许重复。
		var candidate := ""
		for i in range(deck_pool.size() - 1, -1, -1):
			if not hand.has(deck_pool[i]):
				candidate = deck_pool[i]
				deck_pool.remove_at(i)
				break
		if candidate == "":
			candidate = deck_pool.pop_back()
		hand.append(candidate)


func toggle_pick(card_id: String) -> bool:
	if picks.has(card_id):
		picks.erase(card_id)
		return true
	if picks.size() >= picks_per_round:
		return false
	if not hand.has(card_id):
		return false
	picks.append(card_id)
	return true


func unpick(card_id: String) -> void:
	picks.erase(card_id)


func can_confirm() -> bool:
	return picks.size() == picks_per_round


func is_finished() -> bool:
	return round_index >= rounds_total


## 结算本回合：纤维 × 系数 = 产酸；不同纤维来源 = 多样性；含脂肪 = 多样性损失。
func confirm_round() -> Dictionary:
	var fiber_total := 0
	var distinct_fiber := {}
	var fat_total := 0
	for card_id in picks:
		var card: Dictionary = cards.get(card_id, {})
		var fiber := int(card.get("fiber", 0))
		fiber_total += fiber
		if fiber > 0:
			distinct_fiber[card_id] = true
		fat_total += int(card.get("fat", 0))
	var scfa_gain := fiber_total * rule_scfa_per_fiber
	var diversity_gain := distinct_fiber.size() * rule_diversity_gain
	var diversity_loss := rule_diversity_loss if fat_total > 0 else 0
	scfa += scfa_gain
	diversity = maxi(diversity + diversity_gain - diversity_loss, 0)
	for card_id in picks:
		picked_history.append(card_id)
	round_index += 1
	return {
		"round": round_index,
		"fiber": fiber_total,
		"fat": fat_total,
		"scfa_gain": scfa_gain,
		"scfa_total": scfa,
		"diversity_gain": diversity_gain,
		"diversity_loss": diversity_loss,
		"diversity": diversity,
		"finished": is_finished(),
	}


## 名单口径（GDD v4 · A 项）：这一局喂了什么 → 谁上工。
## 映射按卡面 tags 做默认解释（可溶纤维喂双歧/丁酸菌、不可溶喂阿拟、油糖喂大埃），
## 策划若要改口径，后续可用 gameplay.<id>.colony_feed 覆盖，代码这里给的是保守默认。
func colony_summary() -> Dictionary:
	var fibers := {}
	var species := {"shuangqi": 0, "dingding": 0, "ani": 0, "daai": 0}
	for card_id in picked_history:
		var card: Dictionary = cards.get(card_id, {})
		var tags: Array = card.get("tags", [])
		if int(card.get("fiber", 0)) > 0:
			fibers[str(card_id)] = int(fibers.get(str(card_id), 0)) + 1
		if tags.has("soluble"):
			species["shuangqi"] += 1
			species["dingding"] += 1
		elif tags.has("insoluble"):
			species["ani"] += 1
		if tags.has("fat") or tags.has("sugar"):
			species["daai"] += 1
	var fed_species := {}
	for key in species.keys():
		if int(species[key]) > 0:
			fed_species[key] = species[key]
	return {
		"fibers": fibers,
		"species": fed_species,
		"rounds": rounds_total,
		"diversity_delta": mini(fibers.size() * 2, 20),
	}


## 目标判定 + 该套用的 effects（来自 on_complete / on_fail）
func result() -> Dictionary:
	var success := scfa >= target_scfa
	var key := "on_complete" if success else "on_fail"
	var bucket: Dictionary = cfg.get(key, {})
	return {
		"success": success,
		"scfa": scfa,
		"target": target_scfa,
		"diversity": diversity,
		"effects": bucket.get("effects", {}),
		"note": str(bucket.get("note", "")),
	}


func _shuffle() -> void:
	for i in range(deck_pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp := deck_pool[i]
		deck_pool[i] = deck_pool[j]
		deck_pool[j] = tmp
