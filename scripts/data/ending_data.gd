class_name EndingData
extends RefCounted
## 结局页数据（data/endings.json）：按 grade_rules 从当前数值评档，取出文案/科学要点/名单。

const DEFAULT_PATH := "res://data/endings.json"

var raw: Dictionary = {}
var source_path := ""

static func load_file(path: String = DEFAULT_PATH) -> EndingData:
	var d := EndingData.new()
	d.source_path = path
	if not FileAccess.file_exists(path):
		return d
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return d
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) == TYPE_DICTIONARY:
		d.raw = parsed
	return d


func is_loaded() -> bool:
	return not raw.is_empty()


func disclaimer(full: bool = false) -> String:
	return str(raw.get("disclaimer" if full else "disclaimer_short", ""))


func button_label(key: String, fallback: String) -> String:
	var buttons: Dictionary = raw.get("buttons", {})
	return str(buttons.get(key, fallback))


func credits_text() -> String:
	var credits: Dictionary = raw.get("credits", {})
	if credits.is_empty():
		return ""
	var lines: Array[String] = []
	for group in credits.get("groups", []):
		var names: Array = group.get("names", [])
		var parts: PackedStringArray = []
		for n in names:
			parts.append(str(n))
		lines.append("%s：%s" % [str(group.get("role", "")), " / ".join(parts)])
	var licenses: Array = credits.get("license", [])
	if not licenses.is_empty():
		lines.append("")
		lines.append("授权与致谢")
		for item in licenses:
			lines.append("· " + str(item))
	var note := str(credits.get("science_note", ""))
	if note != "":
		lines.append("")
		lines.append(note)
	return "\n".join(PackedStringArray(lines))


func ending_ids() -> Array[String]:
	var out: Array[String] = []
	for key in raw.get("endings", {}).keys():
		out.append(str(key))
	return out


func get_ending(ending_id: String) -> Dictionary:
	var endings: Dictionary = raw.get("endings", {})
	var value: Variant = endings.get(ending_id, {})
	if typeof(value) == TYPE_DICTIONARY and not (value as Dictionary).is_empty():
		return value
	if endings.is_empty():
		return {}
	# 兜底顺序：先按章节前缀找对应条目（ch3_* → final_end），再 ch1_end，最后第一个
	if ending_id.begins_with("ch3_") and endings.has("final_end"):
		return endings["final_end"]
	if ending_id.begins_with("ch2_") and endings.has("ch2_end"):
		return endings["ch2_end"]
	if endings.has("ch1_end"):
		return endings["ch1_end"]
	var first_key: Variant = endings.keys()[0]
	return endings[first_key]


## 按 grade_rules 顺序取第一个命中的档位
func pick_grade(ending: Dictionary, stats: Dictionary) -> String:
	for rule in ending.get("grade_rules", []):
		if typeof(rule) != TYPE_DICTIONARY:
			continue
		var cond: Dictionary = (rule as Dictionary).duplicate(true)
		cond.erase("grade")
		# grade_rules 里除了 grade 之外就是条件本体（通常是 all）
		if RuleEval.eval(cond, {}, stats):
			return str(rule.get("grade", "ok"))
	var grades: Dictionary = ending.get("grades", {})
	if grades.has("ok"):
		return "ok"
	return str(grades.keys()[0]) if not grades.is_empty() else "ok"


func grade_data(ending: Dictionary, grade: String) -> Dictionary:
	var grades: Dictionary = ending.get("grades", {})
	var value: Variant = grades.get(grade, {})
	if typeof(value) == TYPE_DICTIONARY:
		return value
	if grades.has("ok"):
		return grades["ok"]
	return {}
