class_name DialogueRunner
extends Node
## 剧情推进器：按剧本 JSON 走节点、算条件、应用效果、发出动作请求。
## 它不碰 UI，Story 场景订阅信号负责表现；headless 自检也直接驱动它。

signal node_started(node_id: String, node: Dictionary)
signal choices_ready(choices: Array)
signal action_requested(action: String, payload: Dictionary)
signal script_finished()

var data: DialogueData = null
var current_id: String = ""


func start(script_path: String, node_id: String = "") -> bool:
	var d := DialogueData.load_file(script_path)
	if not d.errors.is_empty():
		for e in d.errors:
			push_error("[剧本] " + e)
		return false
	data = d
	if node_id == "" or not data.nodes.has(node_id):
		node_id = data.start
	go_to(node_id)
	return true


func go_to(node_id: String) -> void:
	if data == null or not data.nodes.has(node_id):
		push_error("[剧情] 节点不存在：%s" % node_id)
		return
	current_id = node_id
	var node: Dictionary = data.nodes[node_id]
	GameState.node_id = node_id
	_apply_effects(node.get("effects", {}))
	node_started.emit(node_id, node)
	var choices := visible_choices()
	if not choices.is_empty():
		choices_ready.emit(choices)


## 玩家点击继续：动作节点触发动作，普通节点走 next
func advance() -> void:
	if data == null or current_id == "":
		return
	var node: Dictionary = data.nodes.get(current_id, {})
	if node.has("action"):
		var action := str(node["action"])
		if DialogueData.INTERACTION_ACTIONS.has(action):
			# 互动动作：有 fallback_choices 就先当分支处理（组件数据未到时的兼容垫）
			var fallbacks := visible_choices()
			if not fallbacks.is_empty():
				choices_ready.emit(fallbacks)
				return
		_emit_action(node)
		return
	var nxt := str(node.get("next", ""))
	if nxt != "":
		go_to(nxt)
	else:
		script_finished.emit()


## 玩家选择分支：先记日志、应用效果，再进入目标节点
func choose(index: int) -> void:
	if data == null:
		return
	var choices := visible_choices()
	if index < 0 or index >= choices.size():
		push_warning("[剧情] 选项越界：%d / %d" % [index, choices.size()])
		return
	var choice: Dictionary = choices[index]
	GameState.log_choice(current_id, str(choice.get("text", "")))
	_apply_effects(choice.get("effects", {}))
	var nxt := str(choice.get("next", ""))
	if nxt != "":
		go_to(nxt)
	else:
		script_finished.emit()


## 当前节点经过条件过滤后的可选项
func visible_choices(node: Dictionary = {}) -> Array:
	if node.is_empty():
		if data == null or current_id == "":
			return []
		node = data.nodes.get(current_id, {})
	var raw: Variant = node.get("choices", [])
	if (typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty()) and DialogueData.INTERACTION_ACTIONS.has(str(node.get("action", ""))):
		raw = node.get("fallback_choices", [])
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	for raw_choice in raw:
		if typeof(raw_choice) != TYPE_DICTIONARY:
			continue
		var choice: Dictionary = raw_choice
		if check_condition(choice.get("condition", {})):
			out.append(choice)
	return out


## 条件表达式：{"flag":"x","op":"eq","value":true} / {"stat":"balance","op":">=","value":50}
## 组合：{"all":[...]} / {"any":[...]} / {"not":{...}}
func check_condition(cond: Variant) -> bool:
	return RuleEval.eval(cond, GameState.flags, GameState.stats)


func _apply_effects(effects: Variant) -> void:
	GameState.apply_effects(effects)


func _emit_action(node: Dictionary) -> void:
	var action := str(node.get("action", ""))
	var payload := node.duplicate(true)
	if not payload.has("return_node"):
		payload["return_node"] = ""
	action_requested.emit(action, payload)
