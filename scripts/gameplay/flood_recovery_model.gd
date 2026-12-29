class_name FloodRecoveryModel
extends RefCounted
## 洪水恢复（第三章）玩法模型：12 回合、每回合 4 个调度点，四个动作（排涝/修墙/寻粮/稳信号）。
## 数值全部来自 data/flood_builder.json（策划规格），模型只算数、不碰 UI，headless 自检直接跑。
##
## 一回合的流程：start_round() → allocate() 若干次 → settle_round()
## 漏点回合额外要 patch（拖拽小游戏），第 6 回合有外援抉择（益生菌）。
## 结算产生的 diversity / recovery / used_probiotic 决定第三章落哪个结局。

const ACTION_ORDER := ["drain", "wall", "forage", "signal"]

var cfg: Dictionary = {}
var title := "洪水恢复"
var rounds := 12
var points_per_round := 4
var actions: Dictionary = {}

var health := 30.0
var recovery := 0.0
var diversity := 70.0
var diversity_cap := 80.0
var used_probiotic := false

var round_index := 0          # 0 起：当前回合下标
var points_left := 0
var allocations: Dictionary = {}
var logs: Array[String] = []
var finished := false
var ending_id := ""

var current_event: Dictionary = {}
var current_leak: Dictionary = {}
var leak_patched := false
var drain_demand := 0
var signal_mult := 1
var probiotic_round := 6
var probiotic_asked := false
var substrates := 0


func setup(config: Dictionary) -> bool:
	cfg = config
	if cfg.is_empty():
		return false
	title = str(cfg.get("title", title))
	rounds = int(cfg.get("rounds", rounds))
	points_per_round = int(cfg.get("points_per_round", points_per_round))
	actions = cfg.get("actions", {})
	var start: Dictionary = cfg.get("start_keys", {})
	health = float(start.get("health", health))
	recovery = float(start.get("recovery", recovery))
	diversity = float(start.get("diversity", diversity))
	var deltas: Dictionary = cfg.get("deltas", {})
	diversity_cap = float(deltas.get("diversity_cap", diversity_cap))
	var probiotic: Dictionary = cfg.get("probiotic_choice", {})
	probiotic_round = int(probiotic.get("round", probiotic_round))
	logs.clear()
	return not actions.is_empty()


## 开一回合：算天灾压力、抽事件/漏点、扣自然衰减、发调度点
func start_round() -> void:
	if finished:
		return
	var deltas: Dictionary = cfg.get("deltas", {})
	diversity = clampf(diversity + float(deltas.get("diversity_drain_per_round", 0)), 0.0, diversity_cap)
	allocations.clear()
	points_left = points_per_round
	leak_patched = false
	current_event = _event_for_round(round_index + 1)
	current_leak = _leak_for_round(round_index + 1)
	var pressures: Array = deltas.get("flood_pressure_per_round", [])
	drain_demand = int(pressures[round_index]) if round_index < pressures.size() else 1
	signal_mult = 1
	if not current_event.is_empty():
		var effects: Dictionary = current_event.get("effects", {})
		if bool(effects.get("drain_demand_x2", false)):
			drain_demand *= 2
		if bool(effects.get("signal_x2", false)):
			signal_mult = 2
		if effects.has("health"):
			health = clampf(health + float(effects["health"]), 0.0, 100.0)
		if effects.has("substrates"):
			substrates += int(effects["substrates"])
		logs.append("【事件】%s：%s" % [str(current_event.get("name", "")), str(current_event.get("text", ""))])
	# 回合/调度点由 HUD 常驻显示，日志里不再重复一行


func allocate(action_id: String, delta: int) -> bool:
	if finished or not actions.has(action_id):
		return false
	var current := int(allocations.get(action_id, 0))
	var next := current + delta
	if next < 0:
		return false
	if delta > 0 and points_left <= 0:
		return false
	allocations[action_id] = next
	points_left -= delta
	return true


func allocated(action_id: String) -> int:
	return int(allocations.get(action_id, 0))


## 结束本回合：结算产出 / 水位惩罚 / 漏点惩罚，返回给 UI 看的摘要
func settle_round() -> Dictionary:
	if finished:
		return {}
	var before := {"health": health, "recovery": recovery, "diversity": diversity}
	var gain := 0.0
	var diversity_gain := 0.0
	for action_id in ACTION_ORDER:
		var points := allocated(action_id)
		if points <= 0:
			continue
		var spec: Dictionary = actions.get(action_id, {})
		var per_point := float(spec.get("recovery_per_point", 0))
		if action_id == "signal":
			per_point *= signal_mult
		gain += points * per_point
		diversity_gain += points * float(spec.get("diversity_per_point", 0))
	recovery = clampf(recovery + gain, 0.0, 100.0)
	diversity = clampf(diversity + diversity_gain, 0.0, diversity_cap)
	var deltas: Dictionary = cfg.get("deltas", {})
	var drain_points := allocated("drain")
	if drain_points < drain_demand:
		health = clampf(health + float(deltas.get("drain_shortfall_health", 0)), 0.0, 100.0)
		logs.append("排涝不够（%d/%d）：泡了一夜，健康 %+d" % [drain_points, drain_demand, int(deltas.get("drain_shortfall_health", 0))])
	if not current_leak.is_empty() and not leak_patched:
		recovery = clampf(recovery + float(deltas.get("leak_unpatched_recovery", 0)), 0.0, 100.0)
		health = clampf(health + float(deltas.get("leak_unpatched_health", 0)), 0.0, 100.0)
		logs.append("%s没补上：恢复 %+d / 健康 %+d" % [
			str(current_leak.get("label", "漏点")),
			int(deltas.get("leak_unpatched_recovery", 0)),
			int(deltas.get("leak_unpatched_health", 0)),
		])
	var delta := {
		"health": health - float(before["health"]),
		"recovery": recovery - float(before["recovery"]),
		"diversity": diversity - float(before["diversity"]),
	}
	logs.append("本回合结算：健康 %+.0f · 恢复 %+.0f · 多样性 %+.0f" % [delta["health"], delta["recovery"], delta["diversity"]])
	round_index += 1
	if round_index >= rounds:
		finished = true
		ending_id = resolve_ending(cfg, diversity, recovery, used_probiotic)
		logs.append("【结算】%s" % ending_id)
	return delta


## 补漏点（拖拽小游戏解掉后调用）
func mark_leak_patched() -> void:
	if current_leak.is_empty() or leak_patched:
		return
	leak_patched = true
	var patch: Dictionary = cfg.get("patch_minigame", {})
	var solved: Dictionary = patch.get("solved_effect", {})
	recovery = clampf(recovery + float(solved.get("recovery", 0)), 0.0, 100.0)
	health = clampf(health + float(solved.get("health", 0)), 0.0, 100.0)
	logs.append("%s补上了：恢复 %+d / 健康 %+d" % [
		str(current_leak.get("label", "漏点")),
		int(solved.get("recovery", 0)),
		int(solved.get("health", 0)),
	])


## 外援抉择（第 6 回合，只问一次）：喝 = 立刻回血但压多样性上限
func needs_probiotic_choice() -> bool:
	if finished or probiotic_asked:
		return false
	return round_index + 1 == probiotic_round


func answer_probiotic(accept: bool) -> void:
	if probiotic_asked:
		return
	probiotic_asked = true
	used_probiotic = accept
	var probiotic: Dictionary = cfg.get("probiotic_choice", {})
	var branch: Dictionary = probiotic.get("accept", {}) if accept else probiotic.get("decline", {})
	var effects: Dictionary = branch.get("effects", {})
	if effects.has("recovery"):
		recovery = clampf(recovery + float(effects["recovery"]), 0.0, 100.0)
	if effects.has("diversity_cap_delta"):
		diversity_cap = clampf(diversity_cap + float(effects["diversity_cap_delta"]), 0.0, 100.0)
		diversity = minf(diversity, diversity_cap)
	logs.append("外援抉择：%s" % ("喝（恢复 +15，多样性上限 −20）" if accept else "不喝（让城自己长）"))


## 结局判定：按 flood_builder.endings.rules 逐条匹配，第一个命中的生效
static func resolve_ending(config: Dictionary, diversity_value: float, recovery_value: float, used_probiotic_flag: bool) -> String:
	var endings: Dictionary = config.get("endings", {})
	var rules: Array = endings.get("rules", [])
	for raw_rule in rules:
		if typeof(raw_rule) != TYPE_DICTIONARY:
			continue
		var rule: Dictionary = raw_rule
		var cond: Dictionary = rule.get("cond", {})
		if cond.is_empty() or bool(cond.get("else", false)):
			return str(rule.get("id", "ch3_scars"))
		var ok := true
		if cond.has("diversity_min") and diversity_value < float(cond["diversity_min"]):
			ok = false
		if cond.has("diversity_max") and diversity_value > float(cond["diversity_max"]):
			ok = false
		if cond.has("recovery_min") and recovery_value < float(cond["recovery_min"]):
			ok = false
		if cond.has("used_probiotic") and used_probiotic_flag != bool(cond["used_probiotic"]):
			ok = false
		if ok:
			return str(rule.get("id", "ch3_scars"))
	return "ch3_scars"


func _event_for_round(round_no: int) -> Dictionary:
	for raw_event in cfg.get("events", []):
		if typeof(raw_event) == TYPE_DICTIONARY and int((raw_event as Dictionary).get("round", -1)) == round_no:
			return raw_event
	return {}


func _leak_for_round(round_no: int) -> Dictionary:
	for raw_leak in cfg.get("leaks", []):
		if typeof(raw_leak) == TYPE_DICTIONARY and int((raw_leak as Dictionary).get("round", -1)) == round_no:
			return raw_leak
	return {}


## 当前回合要拖的补丁卡片 / 漏点可接受槽（没有漏点返回空字典）
func patch_panel_data() -> Dictionary:
	var patch: Dictionary = cfg.get("patch_minigame", {})
	if current_leak.is_empty() or patch.is_empty():
		return {}
	var leak_id := str(current_leak.get("id", ""))
	var zones: Array = []
	for raw_zone in patch.get("zones", []):
		if typeof(raw_zone) != TYPE_DICTIONARY:
			continue
		var zone: Dictionary = raw_zone
		if str(zone.get("id", "")) == leak_id:
			zones.append(zone)
	if zones.is_empty():
		return {}
	return {
		"prompt": str(patch.get("prompt", "把对的补丁拖到漏点上")),
		"cards": patch.get("cards", []),
		"zones": zones,
	}
