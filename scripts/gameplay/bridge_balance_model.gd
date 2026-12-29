class_name BridgeBalanceModel
extends RefCounted
## 三桥调度玩法（第二章）：每回合 4 个调度点修三座桥，免疫桥要留在 40–70 带内（不是越高越好）。
## 所有数值/阈值/技能/事件均来自 chapter2.json 的 gameplay 段，代码里不写死。

var cfg: Dictionary = {}
var thresholds: Dictionary = {}
var bridges: Dictionary = {}
var values := {}
var scfa := 0
var scfa_cap := 60
var scfa_per_round := 0
var rounds_total := 5
var round := 0
var points_total := 4
var points_left := 4
var allocations := {}
var repair_per_point := 6
var events: Array = []
var abilities: Array = []
var event: Dictionary = {}
var event_dampen := 0.0
var cooldowns: Dictionary = {}
var last_success := false
var log: Array[String] = []


func setup(gameplay_cfg: Dictionary, visual_thresholds: Dictionary = {}) -> void:
	cfg = gameplay_cfg
	thresholds = visual_thresholds
	bridges = cfg.get("bridges", {})
	values.clear()
	for key in bridges.keys():
		values[str(key)] = int((bridges[key] as Dictionary).get("init", 50))
	rounds_total = int(cfg.get("rounds", 5))
	points_total = int(cfg.get("points_per_round", 4))
	points_left = points_total
	repair_per_point = int(cfg.get("repair_per_point", 6))
	events = cfg.get("events", [])
	abilities = cfg.get("abilities", [])
	var scfa_cfg: Dictionary = cfg.get("scfa", {})
	scfa = int(scfa_cfg.get("init", 8))
	scfa_cap = int(scfa_cfg.get("cap", 60))
	scfa_per_round = int(scfa_cfg.get("per_round", 6))
	round = 0
	last_success = false
	log.clear()
	for ability in abilities:
		cooldowns[str((ability as Dictionary).get("id", ""))] = 0
	start_round()


## 回合开始：产酸、抽事件卡、重置调度点与临时增益
func start_round() -> void:
	if round >= rounds_total:
		return
	round += 1
	points_left = points_total
	allocations = {"barrier": 0, "immune": 0, "brain": 0}
	event_dampen = 0.0
	scfa = mini(scfa + scfa_per_round, scfa_cap)
	if not events.is_empty():
		event = events[(round - 1) % events.size()]
		_apply_effects(event.get("effects", {}), "事件「%s」" % str(event.get("name", "")))
	else:
		event = {}
	for ability_id in cooldowns.keys():
		cooldowns[ability_id] = maxi(int(cooldowns[ability_id]) - 1, 0)


## 调度点分配：delta=+1 修桥，-1 退回
func allocate(bridge_key: String, delta: int) -> bool:
	if not values.has(bridge_key):
		return false
	if delta > 0:
		if points_left <= 0:
			return false
		points_left -= 1
		allocations[bridge_key] = int(allocations.get(bridge_key, 0)) + 1
	elif delta < 0:
		if int(allocations.get(bridge_key, 0)) <= 0:
			return false
		points_left += 1
		allocations[bridge_key] = int(allocations.get(bridge_key, 0)) - 1
	return true


## 技能：扣 SCFA、进冷却、生效（大埃顶班有免疫反噬风险）
func use_ability(ability_id: String) -> bool:
	var ability: Dictionary = _find_ability(ability_id)
	if ability.is_empty():
		return false
	if int(cooldowns.get(ability_id, 0)) > 0:
		return false
	var cost := int(ability.get("cost", 0))
	if scfa < cost:
		return false
	scfa -= cost
	cooldowns[ability_id] = int(ability.get("cooldown", 0))
	_apply_effects(ability.get("effects", {}), "技能「%s」" % str(ability.get("name", "")))
	var risk: Dictionary = ability.get("risk", {})
	if not risk.is_empty():
		var stat_key := str(risk.get("if_stat", ""))
		var value := int(values.get(stat_key, 0))
		if RuleEval.compare(value, str(risk.get("op", ">")), risk.get("value", 999)):
			_apply_effects(risk.get("penalty", {}), "反噬")
			log.append("反噬：%s" % str(risk.get("note", "")))
	return true


## 结算回合：调度点换算成桥值，判定是否达标
func settle_round() -> Dictionary:
	for key in allocations.keys():
		values[key] = clampi(int(values.get(key, 0)) + int(allocations[key]) * repair_per_point, 0, 100)
	last_success = _targets_met()
	log.append("第 %d 回合结算：屏障 %d / 免疫 %d / 脑轴 %d" % [round, values.get("barrier", 0), values.get("immune", 0), values.get("brain", 0)])
	return {"round": round, "values": values.duplicate(true), "success": last_success, "finished": is_finished()}


func is_finished() -> bool:
	return round >= rounds_total


func result() -> Dictionary:
	var success := last_success and _targets_met()
	var key := "on_complete" if success else "on_fail"
	var bucket: Dictionary = cfg.get(key, {})
	return {
		"success": success,
		"effects": bucket.get("effects", {}),
		"note": str(bucket.get("note", "")),
		"values": values.duplicate(true),
	}


## 三桥视觉状态（测试员 V1–V7 断言读这里，阈值来自 visual_thresholds）
func visual_state() -> Dictionary:
	var barrier := int(values.get("barrier", 0))
	var immune := int(values.get("immune", 0))
	var brain := int(values.get("brain", 0))
	return {
		"barrier": barrier,
		"immune": immune,
		"brain": brain,
		"seep": barrier < int(thresholds.get("barrier_seep", 40)),
		"break": barrier < int(thresholds.get("barrier_break", 30)),
		"rain": brain < int(thresholds.get("brain_dim", 40)),
		"patrol_low": immune < int(thresholds.get("immune_low", 40)),
		"patrol_warn": immune > int(thresholds.get("immune_warn", 70)),
		"patrol_overload": immune > int(thresholds.get("immune_overload", 80)),
	}


func _targets_met() -> bool:
	var targets: Dictionary = cfg.get("targets", {})
	var min_bridge := int(targets.get("min_bridge", 35))
	for key in ["barrier", "immune", "brain"]:
		if int(values.get(key, 0)) < min_bridge:
			return false
	if bool(targets.get("immune_in_band", true)):
		var immune := int(values.get("immune", 0))
		if immune < int(thresholds.get("immune_low", 40)) or immune > int(thresholds.get("immune_warn", 70)):
			return false
	return true


func _apply_effects(effects: Variant, source: String) -> void:
	if typeof(effects) != TYPE_DICTIONARY:
		return
	var e: Dictionary = effects
	for key in e.keys():
		var amount := float(e[key])
		if key == "scfa":
			scfa = mini(scfa + int(amount), scfa_cap)
		elif key == "event_dampen":
			event_dampen = float(amount)
		elif values.has(key):
			var scaled := amount
			if event_dampen > 0.0 and amount < 0.0:
				scaled = amount * (1.0 - event_dampen)
			values[key] = clampi(int(round(float(values[key]) + scaled)), 0, 100)
	if source != "":
		log.append(source)


func _find_ability(ability_id: String) -> Dictionary:
	for ability in abilities:
		if str((ability as Dictionary).get("id", "")) == ability_id:
			return ability
	return {}
