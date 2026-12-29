class_name DialogueData
extends RefCounted
## 剧本 JSON 的读取与静态校验（不依赖场景树，可在 headless 自检里单独用）。
## 格式说明见 docs/tech/dialogue_format.md。

const ACTION_GAMEPLAY := "gameplay"
const ACTION_ENDING := "ending"
const ACTION_SCENE := "scene"
## 互动型动作：优先弹互动组件；没有组件数据时走 fallback_choices 兼容垫
const ACTION_MATCH := "match"
const ACTION_HOTSPOT := "hotspot"
const ACTION_DROP := "drop"
## 策划数据里拖拽用 drag_drop + drag_id + gameplay.drag_drops（与 drop/drops 同义，两种都认）
const ACTION_DRAG_DROP := "drag_drop"
const ACTION_DROP_SECTIONS := {
	ACTION_DROP: {"section": "drops", "id_field": "drop_id"},
	ACTION_DRAG_DROP: {"section": "drag_drops", "id_field": "drag_id"},
}
const ACTION_EVIDENCE := "evidence"
## 第三章：章末闸门（无操作，继续走 next）/ 终章结局分叉（按 diversity·recovery·used_probiotic 落 branches）
const ACTION_CHAPTER_GATE := "chapter_gate"
const ACTION_FINAL_END := "final_end"
const INTERACTION_ACTIONS := [ACTION_MATCH, ACTION_HOTSPOT, ACTION_DROP, ACTION_DRAG_DROP, ACTION_EVIDENCE]
const VALID_ACTIONS := [
	ACTION_GAMEPLAY, ACTION_ENDING, ACTION_SCENE,
	ACTION_MATCH, ACTION_HOTSPOT, ACTION_DROP, ACTION_DRAG_DROP,
	ACTION_EVIDENCE,
	ACTION_CHAPTER_GATE, ACTION_FINAL_END,
]

var id: String = ""
var title: String = ""
var start: String = ""
var nodes: Dictionary = {}
var raw: Dictionary = {}
var source_path: String = ""
var errors: Array[String] = []


## 取顶层扩展段（如 characters / scenes / gameplay / science_cards / references）
func get_section(key: String) -> Dictionary:
	var value: Variant = raw.get(key, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


## gameplay 节点的回程：优先 return_node，其次 next，最后首个 fallback。
## 数据漏填 return_node 时不能让玩家被踢回标题，也不能原地打转。
static func resolve_return_node(node: Dictionary) -> String:
	var ret := str(node.get("return_node", ""))
	if ret != "":
		return ret
	var nxt := str(node.get("next", ""))
	if nxt != "":
		return nxt
	var fallbacks: Variant = node.get("fallback_choices", [])
	if typeof(fallbacks) == TYPE_ARRAY and not (fallbacks as Array).is_empty():
		var first: Variant = (fallbacks as Array)[0]
		if typeof(first) == TYPE_DICTIONARY:
			return str((first as Dictionary).get("next", ""))
	return ""


## 互动数据段（matches / hotspots）：v2.1 把它们放在 gameplay 段下，老数据可能在顶层，两处都认
func get_interaction_section(key: String) -> Dictionary:
	var top: Variant = raw.get(key, {})
	if typeof(top) == TYPE_DICTIONARY and not (top as Dictionary).is_empty():
		return top
	var gameplay: Variant = raw.get("gameplay", {})
	if typeof(gameplay) == TYPE_DICTIONARY:
		var nested: Variant = (gameplay as Dictionary).get(key, {})
		if typeof(nested) == TYPE_DICTIONARY:
			return nested
	return {}


static func load_file(path: String) -> DialogueData:
	var d := DialogueData.new()
	d.source_path = path
	if not FileAccess.file_exists(path):
		d.errors.append("剧本文件不存在：%s" % path)
		return d
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		d.errors.append("剧本打不开：%s" % path)
		return d
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		d.errors.append("剧本不是合法 JSON 对象：%s" % path)
		return d
	d._apply(parsed)
	return d


## 校验剧本结构，返回错误列表；空数组表示通过。
func validate() -> Array[String]:
	var out: Array[String] = []
	if id == "":
		out.append("缺少 id")
	if start == "":
		out.append("缺少 start")
	if nodes.is_empty():
		out.append("nodes 为空")
		return out
	if start != "" and not nodes.has(start):
		out.append("start 节点不存在：%s" % start)
	for nid in nodes.keys():
		var raw: Variant = nodes[nid]
		if typeof(raw) != TYPE_DICTIONARY:
			out.append("节点 %s 不是对象" % str(nid))
			continue
		var node: Dictionary = raw
		var next_id := str(node.get("next", ""))
		if next_id != "" and not nodes.has(next_id):
			out.append("%s.next 指向不存在的节点：%s" % [str(nid), next_id])
		var choices: Variant = node.get("choices", [])
		if typeof(choices) != TYPE_ARRAY:
			out.append("%s.choices 不是数组" % str(nid))
			continue
		var fallbacks: Variant = node.get("fallback_choices", [])
		if typeof(fallbacks) == TYPE_ARRAY:
			for i in (fallbacks as Array).size():
				var raw_fallback: Variant = (fallbacks as Array)[i]
				if typeof(raw_fallback) != TYPE_DICTIONARY:
					continue
				var fb_next := str((raw_fallback as Dictionary).get("next", ""))
				if fb_next != "" and not nodes.has(fb_next):
					out.append("%s.fallback_choices[%d].next 指向不存在的节点：%s" % [str(nid), i, fb_next])
		for i in choices.size():
			var raw_choice: Variant = choices[i]
			if typeof(raw_choice) != TYPE_DICTIONARY:
				out.append("%s.choices[%d] 不是对象" % [str(nid), i])
				continue
			var choice: Dictionary = raw_choice
			var c_next := str(choice.get("next", ""))
			if c_next != "" and not nodes.has(c_next):
				out.append("%s.choices[%d].next 指向不存在的节点：%s" % [str(nid), i, c_next])
		if node.has("action"):
			var action := str(node["action"])
			if not VALID_ACTIONS.has(action):
				out.append("%s.action 未知动作：%s" % [str(nid), action])
			elif action == ACTION_GAMEPLAY and str(node.get("gameplay_id", "")) == "":
				out.append("%s 是 gameplay 动作但缺少 gameplay_id" % str(nid))
			elif action == ACTION_SCENE and str(node.get("path", "")) == "":
				out.append("%s 是 scene 动作但缺少 path" % str(nid))
			elif action == ACTION_MATCH:
				var match_id := str(node.get("match_id", ""))
				if match_id == "":
					out.append("%s 是 match 动作但缺少 match_id" % str(nid))
				elif not get_interaction_section("matches").has(match_id):
					out.append("%s.match_id 在 matches 段里不存在：%s" % [str(nid), match_id])
			elif action == ACTION_HOTSPOT:
				var hotspot_id := str(node.get("hotspot_id", ""))
				if hotspot_id == "":
					out.append("%s 是 hotspot 动作但缺少 hotspot_id" % str(nid))
				elif not get_interaction_section("hotspots").has(hotspot_id):
					out.append("%s.hotspot_id 在 hotspots 段里不存在：%s" % [str(nid), hotspot_id])
			elif action == ACTION_EVIDENCE:
				var evidence_id := str(node.get("evidence_id", ""))
				if evidence_id == "":
					out.append("%s 是 evidence 动作但缺少 evidence_id" % str(nid))
				elif not get_interaction_section("evidence").has(evidence_id):
					out.append("%s.evidence_id 在 evidence 段里不存在：%s" % [str(nid), evidence_id])
			elif ACTION_DROP_SECTIONS.has(action):
				var drop_spec: Dictionary = ACTION_DROP_SECTIONS[action]
				var drop_field := str(drop_spec["id_field"])
				var drop_section := str(drop_spec["section"])
				var drop_id := str(node.get(drop_field, ""))
				if drop_id == "":
					out.append("%s 是 %s 动作但缺少 %s" % [str(nid), action, drop_field])
				elif not get_interaction_section(drop_section).has(drop_id):
					out.append("%s.%s 在 %s 段里不存在：%s" % [str(nid), drop_field, drop_section, drop_id])
			elif action == ACTION_FINAL_END:
				var branches: Variant = node.get("branches", {})
				if typeof(branches) != TYPE_DICTIONARY or (branches as Dictionary).is_empty():
					out.append("%s 是 final_end 动作但缺少 branches" % str(nid))
				else:
					for branch_key in (branches as Dictionary).keys():
						var branch_target := str((branches as Dictionary)[branch_key])
						if branch_target != "" and not nodes.has(branch_target):
							out.append("%s.branches[%s] 指向不存在的节点：%s" % [str(nid), str(branch_key), branch_target])
	return out


## 从 start 出发做一次可达性检查，返回不可达节点 id 列表（用于自检/QA）。
func unreachable_nodes() -> Array[String]:
	var out: Array[String] = []
	if nodes.is_empty() or not nodes.has(start):
		return out
	var seen := {start: true}
	var queue: Array[String] = [start]
	while not queue.is_empty():
		var nid: String = queue.pop_front()
		var node: Dictionary = nodes[nid]
		var targets: Array[String] = []
		var nxt := str(node.get("next", ""))
		if nxt != "":
			targets.append(nxt)
		var ret := str(node.get("return_node", ""))
		if ret != "":
			targets.append(ret)
		for choice in node.get("choices", []):
			var cn := str(choice.get("next", ""))
			if cn != "":
				targets.append(cn)
		for fallback in node.get("fallback_choices", []):
			if typeof(fallback) != TYPE_DICTIONARY:
				continue
			var fn := str((fallback as Dictionary).get("next", ""))
			if fn != "":
				targets.append(fn)
		# final_end 的 branches 是合法跳转（第三章三结局），不算不可达
		var branches: Variant = node.get("branches", {})
		if typeof(branches) == TYPE_DICTIONARY:
			for branch_key in (branches as Dictionary).keys():
				var branch_target := str((branches as Dictionary)[branch_key])
				if branch_target != "":
					targets.append(branch_target)
		for t in targets:
			if nodes.has(t) and not seen.has(t):
				seen[t] = true
				queue.append(t)
	for nid in nodes.keys():
		if not seen.has(nid):
			out.append(str(nid))
	return out


func _apply(d: Dictionary) -> void:
	raw = d
	id = str(d.get("id", ""))
	if id == "" and source_path != "":
		# 剧本没写 id 时用文件名兜底（ch3 目前没写），不算结构错误
		id = source_path.get_file().get_basename()
	title = str(d.get("title", ""))
	start = str(d.get("start", ""))
	var raw_nodes: Variant = d.get("nodes", {})
	nodes = raw_nodes if typeof(raw_nodes) == TYPE_DICTIONARY else {}
	errors = validate()
