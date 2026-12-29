extends Control
## 制作名录（设置里的入口）——**和「退出游戏」时播的是同一屏**。
##
## 两个入口不能是两套皮，所以这里不再画自己的东西：整屏交给 credits_roll.gd，
## 只把 exit_mode 置 false（带返回按钮、Esc 关、播到末尾停住不发 finished）。
##
## 文本仍然只有一份来源：滚动列读 data/credits.json，授权段读 data/credits.txt
## （后者与 docs/audio/署名-Credits-粘贴块.txt 逐字节一致，SelfTest 有断言）。

signal closed

const RollScript := preload("res://scripts/ui/credits_roll.gd")

var _roll: CanvasLayer = null


func _ready() -> void:
	z_index = 14
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_roll = RollScript.new()
	_roll.exit_mode = false
	_roll.closed.connect(_on_roll_closed)
	add_child(_roll)
	visibility_changed.connect(_sync_roll)
	_sync_roll()


func _sync_roll() -> void:
	# CanvasLayer 不是 CanvasItem：父 Control 隐藏不会连带它，必须手动同步，
	# 否则关掉设置页之后名录还挂在屏幕上（而且还在滚）。
	if _roll == null or not is_instance_valid(_roll):
		return
	_roll.visible = visible
	if visible:
		# 关过一次之后 roll 已经 done，不重置就「再打开是一张静止图」
		_roll.restart()
	else:
		_roll.set_process(false)


func _on_roll_closed() -> void:
	visible = false
	closed.emit()


func close() -> void:
	if _roll != null and is_instance_valid(_roll):
		_roll.close()
	else:
		visible = false
		closed.emit()


## 屏上真正渲染出来的文字（自测断言授权四要素与曲名都在里面：
## 字体 fallback 掉一个字符、容器把末尾裁掉，这类失效肉眼一辈子看不出来）
func rendered_text() -> String:
	var parts: Array[String] = []
	_collect_text(self, parts)
	return "\n".join(parts)


func _collect_text(node: Node, out: Array[String]) -> void:
	if node is Label and (node as Label).visible:
		var t := (node as Label).text
		if t != "":
			out.append(t)
	elif node is Button and (node as Button).visible:
		var bt := (node as Button).text
		if bt != "":
			out.append(bt)
	for child in node.get_children():
		_collect_text(child, out)
