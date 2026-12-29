class_name ColonyModel
extends RefCounted
## 菌群构筑 + 交叉喂养（规格 v1）：
## 卡组不是买来的，是养出来的——手牌按四菌「群落配比」加权抽取，配比随投喂变化。
## 数据：data/deck_builder.json（契约见 docs/菌群构筑-机制规格-v1.md §7）。

var cfg: Dictionary = {}
var cards: Dictionary = {}
var species: Array = []
var shares: Dictionary = {}
var chains: Array = []
var pool: Dictionary = {}
var hand: Array[String] = []
var plays: Array[String] = []
var played_history: Array[String] = []
var hand_size := 4
var plays_per_round := 2
var rounds_total := 8
var event_rounds: Array = [4, 7]
var round := 0
var score := 0
var barrier := 40
var combo_log: Array[String] = []
## 结构化日志事件（与 combo_log 一一对应、同序）：文案不在这里拼，
## 由前端拿 data/colony_log_copy.json 的 events 模板代入。combo_log 保留给自检与旧调用方。
var log_events: Array[Dictionary] = []
var round_bonus := 0.0
var preset_id := "balanced"
var rng := RandomNumberGenerator.new()
## 引导段（deck_builder.tutorial）：前三回合强制手牌，靠示范而不是靠运气出连锁
var tutorial_hint := ""
## 生态位竞争（规格 §1）：6 个持久槽位，起始四菌各占基础定殖位
var slots: Array[String] = []
var niche: Dictionary = {}
var slot_count := 6
var chain_hold_barrier := 2
var chain_hold_score := 15
var held_chains: Array = []
## 信息成本（规格 §2 构筑侧）：手牌默认只亮 N 张，花 1 出牌数全翻
var fog: Dictionary = {}
var hand_revealed := false
var plays_budget := 2


func setup(config: Dictionary, preset: String = "balanced", seed_value: int = -1) -> void:
	cfg = config
	preset_id = preset
	cards.clear()
	for card in config.get("cards", []):
		cards[str((card as Dictionary).get("id", ""))] = card
	species = config.get("species", [])
	chains = config.get("chains", [])
	var hand_cfg: Dictionary = config.get("hand", {})
	hand_size = int(hand_cfg.get("size", 4))
	var turn_cfg: Dictionary = config.get("turn", {})
	plays_per_round = int(turn_cfg.get("plays_max", 2))
	rounds_total = int(turn_cfg.get("rounds", 8))
	event_rounds = turn_cfg.get("event_rounds", [4, 7])
	# 生态位（数据缺省时用规格默认值，前端先能跑）
	niche = config.get("niche", {})
	slot_count = int(niche.get("slots", 6))
	chain_hold_barrier = int(niche.get("chain_hold_barrier", 2))
	chain_hold_score = int(niche.get("chain_hold_score", 15))
	slots.clear()
	var base_slots: Array = niche.get("start", ["_base_shuangqi", "_base_ani", "_base_dingding", "_base_daai"])
	for raw_base in base_slots:
		slots.append(str(raw_base))
	fog = config.get("fog", {})
	hand_revealed = false
	pool = (config.get("start_pool", {}) as Dictionary).duplicate(true)
	barrier = int(pool.get("barrier", 40))
	shares.clear()
	for item in species:
		shares[str((item as Dictionary).get("id", ""))] = float((item as Dictionary).get("share", 0.25))
	for item in config.get("presets", []):
		if str((item as Dictionary).get("id", "")) == preset:
			var preset_shares: Dictionary = (item as Dictionary).get("shares", {})
			for key in preset_shares.keys():
				shares[str(key)] = float(preset_shares[key])
	score = 0
	round = 0
	combo_log.clear()
	log_events.clear()
	played_history.clear()
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	start_round()


## 按菌群配比加权抽牌（同一手牌不重复）；引导轮用策划写死的示范手牌
func start_round() -> void:
	if round >= rounds_total:
		return
	round += 1
	plays.clear()
	round_bonus = 0.0
	hand.clear()
	tutorial_hint = ""
	hand_revealed = false
	plays_budget = plays_per_round
	var forced := _tutorial_round(round)
	if not forced.is_empty():
		for raw_id in forced.get("hand", []):
			var forced_id := str(raw_id)
			if cards.has(forced_id) and not hand.has(forced_id) and hand.size() < hand_size:
				hand.append(forced_id)
		tutorial_hint = str(forced.get("hint", ""))
	var guard := 0
	while hand.size() < hand_size and guard < 200:
		guard += 1
		var card_id := _weighted_draw()
		if card_id == "":
			break
		if not hand.has(card_id):
			hand.append(card_id)


## 引导轮：前三回合用策划写死的示范手牌（随机抽牌自然出连锁只有 11.7%，教不会人）
func _tutorial_round(round_no: int) -> Dictionary:
	var tutorial: Dictionary = cfg.get("tutorial", {})
	if tutorial.is_empty() or str(tutorial.get("mode", "")) != "force_hand":
		return {}
	var free_from := int(tutorial.get("free_from_round", 0))
	if free_from > 0 and round_no >= free_from:
		return {}
	var rounds: Dictionary = tutorial.get("rounds", {})
	var entry: Variant = rounds.get(str(round_no), {})
	return entry if typeof(entry) == TYPE_DICTIONARY else {}


func _weighted_draw() -> String:
	var total := 0.0
	for key in shares.keys():
		total += maxf(float(shares[key]), 0.0)
	if total <= 0.0:
		return ""
	var roll := rng.randf() * total
	var acc := 0.0
	var chosen_species := ""
	for key in shares.keys():
		acc += maxf(float(shares[key]), 0.0)
		if roll <= acc:
			chosen_species = str(key)
			break
	var candidates: Array[String] = []
	for card_id in cards.keys():
		if str((cards[card_id] as Dictionary).get("species", "")) == chosen_species:
			candidates.append(str(card_id))
	if candidates.is_empty():
		return ""
	return candidates[rng.randi_range(0, candidates.size() - 1)]


## 出牌：先过生态位（同卡不可重复定殖 / 同物种换株不换位 / 槽满要挤占），再结算 requires 与 out
func play(card_id: String) -> Dictionary:
	if plays.size() >= plays_budget or not cards.has(card_id) or not hand.has(card_id):
		return {}
	if slots.has(card_id):
		combo_log.append("%s 已经在城里了——同卡不能重复定殖" % _card_name(card_id))
		_log_event("duplicate", {"card": _card_name(card_id)})
		return {"blocked": true, "reason": "already_colonized"}
	var card_species := str((cards[card_id] as Dictionary).get("species", ""))
	var same_slot := _slot_of_species(card_species)
	if same_slot >= 0:
		# 换株不换位：同物种的卡替换掉自己那一格，不产生取舍成本
		slots[same_slot] = card_id
	elif slots.size() < slot_count:
		slots.append(card_id)
	else:
		var candidates: Array[String] = []
		for slot_id in slots:
			if not str(slot_id).begins_with("_base_"):
				candidates.append(str(slot_id))
		combo_log.append("城里位置满了：%s 要进来，得挤掉一张" % _card_name(card_id))
		_log_event("slot_full", {"card": _card_name(card_id)})
		return {"blocked": true, "need_evict": true, "card": card_id, "candidates": candidates}
	return _apply_card(card_id)


## 槽满时的挤占：先挤掉选中的在槽卡，再把这张打出去
func play_with_evict(card_id: String, evicted_slot: String) -> Dictionary:
	if plays.size() >= plays_budget or not cards.has(card_id) or not hand.has(card_id):
		return {}
	if evicted_slot == "" or not slots.has(evicted_slot):
		return {}
	slots.erase(evicted_slot)
	slots.append(card_id)
	combo_log.append("挤占：%s 出城，%s 进城（链可能要断）" % [_slot_name(evicted_slot), _card_name(card_id)])
	_log_event("evict", {"evicted": _slot_name(evicted_slot), "card": _card_name(card_id)})
	return _apply_card(card_id)


func _apply_card(card_id: String) -> Dictionary:
	var card: Dictionary = cards[card_id]
	var requires: Dictionary = card.get("requires", {})
	for key in requires.keys():
		if int(pool.get(key, 0)) < int(requires[key]):
			combo_log.append("%s 缺底物，没打出去" % str(card.get("name", card_id)))
			_log_event("blocked", {"card": str(card.get("name", card_id))})
			return {"blocked": true}
	for key in requires.keys():
		pool[key] = int(pool.get(key, 0)) - int(requires[key])
	var chain_multiplier := 1.0
	if can_chain_into(card_id):
		chain_multiplier = 1.0 + round_bonus
		for chain in chains:
			var steps: Array = (chain as Dictionary).get("steps", [])
			if steps.has(plays[-1]) and steps.has(card_id) and steps.find(card_id) == steps.find(plays[-1]) + 1:
				chain_multiplier *= float((chain as Dictionary).get("bonus", 1.0))
				var chain_name := str((chain as Dictionary).get("name", ""))
				var prev_name := str(cards[plays[-1]].get("name", ""))
				var cur_name := str(card.get("name", ""))
				combo_log.append("生态连锁 · %s：%s → %s" % [chain_name, prev_name, cur_name])
				_log_event("combo", {"chain": chain_name, "prev": prev_name, "card": cur_name})
				break
	var out: Dictionary = card.get("out", {})
	var gained := 0.0
	for key in out.keys():
		var amount := float(out[key])
		if key == "barrier":
			barrier = clampi(barrier + int(round(amount * chain_multiplier)), 0, 100)
			gained += absf(amount) * chain_multiplier
		elif key == "share_daai":
			shares["daai"] = clampf(float(shares.get("daai", 0.25)) + amount, 0.10, 0.55)
			_normalize_shares()
		elif key == "chain_bonus":
			round_bonus += amount
		else:
			var scaled := int(round(amount * chain_multiplier))
			pool[key] = maxi(int(pool.get(key, 0)) + scaled, 0)
			gained += absf(scaled)
	plays.append(card_id)
	played_history.append(card_id)
	score += int(round(gained * 10))
	return {"blocked": false, "gained": int(round(gained)), "card": card, "combo": chain_multiplier > 1.0}


func can_chain_into(card_id: String) -> bool:
	if plays.is_empty() or not cards.has(card_id):
		return false
	var previous := plays[-1]
	for chain in chains:
		var steps: Array = (chain as Dictionary).get("steps", [])
		if not (steps.has(previous) and steps.has(card_id)):
			continue
		if steps.find(card_id) == steps.find(previous) + 1:
			return true
	return false


## 回合结算：更新菌群配比（构筑=养护）+ 稳定群落奖励（整条链在槽里才给），进入下一回合
func settle_round() -> Dictionary:
	_update_shares()
	held_chains = matched_chains()
	if not held_chains.is_empty():
		# 稳定群落奖励：链卡都还在槽里 → 本回合屏障/分数加算（挤掉链卡就没有了）
		barrier = clampi(barrier + chain_hold_barrier * held_chains.size(), 0, 100)
		score += chain_hold_score * held_chains.size()
		var stable_chains := "、".join(PackedStringArray(_chain_names(held_chains)))
		var stable_barrier := chain_hold_barrier * held_chains.size()
		var stable_score := chain_hold_score * held_chains.size()
		combo_log.append("群落稳定 · %s：屏障 +%d、分数 +%d" % [stable_chains, stable_barrier, stable_score])
		_log_event("stable", {"chain": stable_chains, "barrier": stable_barrier, "score": stable_score})
	var summary := {
		"round": round, "score": score, "barrier": barrier,
		"shares": shares.duplicate(true), "finished": round >= rounds_total,
		"event": event_rounds.has(round), "held_chains": held_chains.duplicate(),
	}
	if round >= rounds_total:
		summary["chains"] = matched_chains()
	return summary


func _chain_names(ids: Array) -> Array[String]:
	var out: Array[String] = []
	for chain in chains:
		if ids.has(str((chain as Dictionary).get("id", ""))):
			out.append(str((chain as Dictionary).get("name", "")))
	return out


func _card_name(card_id: String) -> String:
	if cards.has(card_id):
		return str((cards[card_id] as Dictionary).get("name", card_id))
	return card_id


func _slot_name(slot_id: String) -> String:
	if slot_id.begins_with("_base_"):
		return "基础定殖位（%s）" % slot_id.substr(6)
	return _card_name(slot_id)


## 这一格属于哪个物种（基础位直接读后缀，卡位读卡的 species）
func _slot_of_species(species_id: String) -> int:
	if species_id == "":
		return -1
	for i in slots.size():
		var slot_id := str(slots[i])
		var slot_species := ""
		if slot_id.begins_with("_base_"):
			slot_species = slot_id.substr(6)
		elif cards.has(slot_id):
			slot_species = str((cards[slot_id] as Dictionary).get("species", ""))
		if slot_species == species_id:
			return i
	return -1


# ---------------- 信息成本（构筑侧） ----------------

## 当前能亮出几张手牌（默认只亮 preview_visible 张）
func preview_visible() -> int:
	if hand_revealed:
		return hand_size
	return int(fog.get("preview_visible", hand_size))


func reveal_cost() -> int:
	return int(fog.get("preview_cost_plays", 0))


## 采样翻牌：花掉出牌数上限的 1 点，换来本回合全部手牌可见
func can_reveal() -> bool:
	var cost := reveal_cost()
	return cost > 0 and not hand_revealed and plays_budget - plays.size() > cost


func reveal_hand() -> bool:
	if not can_reveal():
		return false
	plays_budget -= reveal_cost()
	hand_revealed = true
	combo_log.append("花了 1 点行动力采样：本回合 %d 张手牌全部可见" % hand_size)
	_log_event("sample", {"count": hand_size})
	return true


## 配比更新：s_i += 0.05 × (本回合该菌产出占比 × 4 − 1)，clamp 0.10–0.55
func _update_shares() -> void:
	var produced: Dictionary = {}
	for card_id in plays:
		var card: Dictionary = cards.get(card_id, {})
		var species_id := str(card.get("species", ""))
		var amount := 0.0
		for key in (card.get("out", {}) as Dictionary).keys():
			if key in ["acetate", "butyrate", "generic", "mucus", "barrier"]:
				amount += absf(float((card.get("out", {}) as Dictionary)[key]))
		produced[species_id] = float(produced.get(species_id, 0.0)) + amount
	var total := 0.0
	for key in produced.keys():
		total += float(produced[key])
	if total <= 0.0:
		return
	for species_id in shares.keys():
		var contribution := float(produced.get(species_id, 0.0)) / total
		shares[species_id] = clampf(float(shares[species_id]) + 0.05 * (contribution * 4.0 - 1.0), 0.10, 0.55)
	_normalize_shares()


func _normalize_shares() -> void:
	var total := 0.0
	for key in shares.keys():
		total += float(shares[key])
	if total <= 0.0:
		return
	for key in shares.keys():
		shares[key] = float(shares[key]) / total


## 链判定看「当前在槽集合」而不是打过的历史：挤掉链卡，链就断（规格 §1）
func matched_chains() -> Array[String]:
	var out: Array[String] = []
	for chain in chains:
		var steps: Array = (chain as Dictionary).get("steps", [])
		if steps.is_empty():
			continue
		var ok := true
		for step in steps:
			if not slots.has(str(step)):
				ok = false
				break
		if ok:
			out.append(str((chain as Dictionary).get("id", "")))
	return out


## 记一条结构化日志：只给事件名 + 变量，文案由前端从 colony_log_copy.json 取。
## 与 combo_log 同序一一对应（combo_log 留着给自检和旧调用方，不改它的内容）。
func _log_event(event_key: String, vars: Dictionary) -> void:
	log_events.append({"event": event_key, "vars": vars.duplicate(true)})


func result() -> Dictionary:
	return {"score": score, "barrier": barrier, "chains": matched_chains(), "shares": shares.duplicate(true),
		"combo_log": combo_log.duplicate(), "log_events": log_events.duplicate(true)}


## 尺度缩放（4 档）：同一张卡在分子/菌/菌城/宿主尺度下的解释
func describe_at_scale(level: int, card_id: String) -> String:
	if not cards.has(card_id):
		return ""
	var card: Dictionary = cards[card_id]
	match level:
		0:
			return "分子尺度：%s 的产物在肠腔里参与反应。" % str(card.get("name", card_id))
		1:
			return str(card.get("text_micro", ""))
		2:
			return "菌城尺度：%s 让城墙和粮仓发生了变化。" % str(card.get("name", card_id))
		_:
			return str(card.get("text_macro", ""))
