class_name RuleEval
extends RefCounted
## 条件/判定求值（剧情分支、结局评级共用）。
## 条件写法见 docs/tech/dialogue_format.md：
##   {"flag": "x", "op": "eq", "value": true}
##   {"stat": "balance", "op": ">=", "value": 50}
##   {"all": [...]} / {"any": [...]} / {"not": {...}}


static func eval(cond: Variant, flags: Dictionary, stats: Dictionary) -> bool:
	if typeof(cond) != TYPE_DICTIONARY:
		return true
	var d: Dictionary = cond
	if d.is_empty():
		return true
	if d.has("all"):
		for sub in d["all"]:
			if not eval(sub, flags, stats):
				return false
		return true
	if d.has("any"):
		for sub in d["any"]:
			if eval(sub, flags, stats):
				return true
		return false
	if d.has("not"):
		return not eval(d["not"], flags, stats)
	if d.has("flag"):
		return compare(flags.get(str(d["flag"]), false), str(d.get("op", "eq")), d.get("value", true))
	if d.has("stat"):
		return compare(float(stats.get(str(d["stat"]), 0.0)), str(d.get("op", ">=")), float(d.get("value", 0.0)))
	return true


static func compare(a: Variant, op: String, b: Variant) -> bool:
	match op:
		"eq":
			return a == b
		"ne":
			return a != b
		"gt", ">":
			return float(a) > float(b)
		"gte", ">=":
			return float(a) >= float(b)
		"lt", "<":
			return float(a) < float(b)
		"lte", "<=":
			return float(a) <= float(b)
		_:
			return a == b
