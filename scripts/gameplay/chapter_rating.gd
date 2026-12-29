class_name ChapterRating
extends RefCounted
## 章末评级（玩法深度规格 §3）：
##   score = 100 × (0.5×目标分 + 0.3×失误分 + 0.2×效率分)
##   目标分 = 达成目标数 / 目标总数
##   失误分 = 1 − 0.2×失误数（封底 0）
##   效率分 = 剩余行动点 / 总行动点
## 只提示「哪一项最拖分 + 一句改进方向」，不泄具体选择。

const WEIGHTS := {"goal": 0.5, "mistake": 0.3, "efficiency": 0.2}
const GRADES := {"S": 85.0, "A": 65.0}
const MISTAKE_STEP := 0.2


## 返回 {score, grade, components:{goal,mistake,efficiency}, weakest, hint}
static func evaluate(goals_met: int, goals_total: int, mistakes: int, points_left: int, points_total: int) -> Dictionary:
	var goal := 1.0 if goals_total <= 0 else clampf(float(goals_met) / float(goals_total), 0.0, 1.0)
	var mistake := clampf(1.0 - MISTAKE_STEP * float(maxi(mistakes, 0)), 0.0, 1.0)
	var efficiency := 1.0 if points_total <= 0 else clampf(float(points_left) / float(points_total), 0.0, 1.0)
	var score := 100.0 * (
		WEIGHTS["goal"] * goal + WEIGHTS["mistake"] * mistake + WEIGHTS["efficiency"] * efficiency)
	# 最拖分的一项：按「权重 × 缺口」算，缺口最大的那个
	var gaps := {
		"goal": WEIGHTS["goal"] * (1.0 - goal),
		"mistake": WEIGHTS["mistake"] * (1.0 - mistake),
		"efficiency": WEIGHTS["efficiency"] * (1.0 - efficiency),
	}
	var weakest := "goal"
	for key in gaps.keys():
		if float(gaps[key]) > float(gaps[weakest]):
			weakest = key
	return {
		"score": roundi(score),
		"grade": grade_of(score),
		"components": {"goal": goal, "mistake": mistake, "efficiency": efficiency},
		"weakest": weakest,
		"hint": hint_for(weakest),
	}


static func grade_of(score: float) -> String:
	if score >= float(GRADES["S"]):
		return "S"
	if score >= float(GRADES["A"]):
		return "A"
	return "B"


## 只说方向，不给答案（不提示具体该点哪座桥）
static func hint_for(weakest: String) -> String:
	match weakest:
		"goal":
			return "目标没达成：这章有硬指标没兜住，下局优先保底线。"
		"mistake":
			return "失误拖了分：有几处该补的没补，复盘里能看到是哪几类。"
		"efficiency":
			return "行动点没用完：回合结束前还有余量，说明分配得偏保守。"
	return ""
