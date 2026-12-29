class_name LinkMatchPanel
extends Control
## 连线配对组件：把左列与右列按因果顺序连起来，连错当场提示、可重连。
## 数据格式（节点字段 link_match）：
## {prompt, pairs:[{left, right}], hint}
## 用途：复述检查（纤维→发酵→SCFA→上皮→黏液）。

signal solved()

const LEFT_X := 40.0
const RIGHT_X := 420.0
const START_Y := 150.0
const ROW_H := 62.0
const BTN_W := 260.0
const BTN_H := 48.0
## 美术建议：芯片内侧 6px 吸附锚点，玩家一眼知道从哪下手连线
const ANCHOR_COLOR := Color(0.306, 0.788, 0.910, 0.6)
const ANCHOR_SIZE := 6.0

var _left_buttons: Array[Button] = []
var _right_buttons: Array[Button] = []
var _lines: Array[Line2D] = []
var _pairs: Array = []
var _selected_left := -1
var _matched: Dictionary = {}
var _lines_drawn := 0
var _label: Label
var _hint_label: Label
var _fail_hint := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_label = Label.new()
	_label.name = "Prompt"
	# y=96 起：让开顶部章节条（hud 在 y<80），不压字
	_label.position = Vector2(LEFT_X, 96)
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_color", Palette.MICRO_TEXT)
	_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.04, 0.08, 0.85))
	_label.add_theme_constant_override("shadow_offset_x", 1)
	_label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(_label)
	_hint_label = Label.new()
	_hint_label.name = "Hint"
	_hint_label.position = Vector2(LEFT_X, 440)
	_hint_label.add_theme_font_size_override("font_size", 17)
	_hint_label.add_theme_color_override("font_color", Palette.BADGE_D)
	# 场景底图会变（油雨琥珀/永夜墨蓝），提示条自己带深底才保证任何底图上都读得清
	var hint_bg := StyleBoxFlat.new()
	hint_bg.bg_color = Color(0.02, 0.04, 0.08, 0.65)
	hint_bg.set_corner_radius_all(6)
	hint_bg.content_margin_left = 12.0
	hint_bg.content_margin_right = 12.0
	hint_bg.content_margin_top = 6.0
	hint_bg.content_margin_bottom = 6.0
	_hint_label.add_theme_stylebox_override("normal", hint_bg)
	add_child(_hint_label)


func setup(data: Dictionary) -> void:
	for child in get_children():
		if child != _label and child != _hint_label:
			child.queue_free()
	_left_buttons.clear()
	_right_buttons.clear()
	_lines.clear()
	_matched.clear()
	_selected_left = -1
	_lines_drawn = 0
	_label.text = str(data.get("prompt", "把两侧按因果顺序连起来"))
	_fail_hint = str(data.get("fail_hint", ""))
	# 初始提示是「怎么连」的说明（灰蓝），连错时才转成红黄并给纠错信息
	if _hint_label != null:
		_hint_label.text = str(data.get("hint", ""))
		_hint_label.add_theme_color_override("font_color", Palette.BADGE_D)
	_pairs = data.get("pairs", [])
	var rights: Array = []
	for pair in _pairs:
		if typeof(pair) == TYPE_DICTIONARY:
			rights.append(str((pair as Dictionary).get("right", "")))
	rights.shuffle()
	for i in _pairs.size():
		var left_text := str((_pairs[i] as Dictionary).get("left", ""))
		var left_btn := _make_item(left_text, Vector2(LEFT_X, START_Y + i * ROW_H), true)
		left_btn.pressed.connect(_on_left_pressed.bind(i))
		_left_buttons.append(left_btn)
	for i in rights.size():
		var right_btn := _make_item(str(rights[i]), Vector2(RIGHT_X, START_Y + i * ROW_H), false)
		right_btn.pressed.connect(_on_right_pressed.bind(i))
		_right_buttons.append(right_btn)


func _make_item(text: String, pos: Vector2, is_left: bool) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.position = pos
	btn.custom_minimum_size = Vector2(BTN_W, BTN_H)
	btn.size = Vector2(BTN_W, BTN_H)
	btn.add_theme_font_size_override("font_size", 19)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT if is_left else HORIZONTAL_ALIGNMENT_RIGHT
	add_child(btn)
	_add_anchor_dot(btn, is_left)
	return btn


## 芯片内侧的吸附锚点（左列在右缘、右列在左缘），连线从这里出发
func _add_anchor_dot(btn: Button, is_left: bool) -> void:
	var dot := Panel.new()
	dot.name = "Anchor"
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dot.size = Vector2(ANCHOR_SIZE, ANCHOR_SIZE)
	var style := StyleBoxFlat.new()
	style.bg_color = ANCHOR_COLOR
	style.set_corner_radius_all(int(ANCHOR_SIZE * 0.5))
	dot.add_theme_stylebox_override("panel", style)
	var x := btn.position.x + (BTN_W - ANCHOR_SIZE if is_left else 0.0)
	dot.position = Vector2(x, btn.position.y + BTN_H * 0.5 - ANCHOR_SIZE * 0.5)
	add_child(dot)


func _on_left_pressed(index: int) -> void:
	if _matched.has(index):
		return
	_selected_left = index
	for i in _left_buttons.size():
		_left_buttons[i].modulate = Color(0.72, 0.9, 0.18, 1) if i == index else Color.WHITE


func _on_right_pressed(index: int) -> void:
	if _selected_left < 0:
		_hint_label.text = "先点左边，再点右边。"
		return
	var left_text := str((_pairs[_selected_left] as Dictionary).get("left", ""))
	var right_text := str(_right_buttons[index].text)
	var expected := str((_pairs[_selected_left] as Dictionary).get("right", ""))
	if right_text != expected:
		var msg := "顺序不对：%s 应该连到「%s」。" % [left_text, expected]
		if _fail_hint != "":
			msg += "\n" + _fail_hint
		_hint_label.text = msg
		_hint_label.add_theme_color_override("font_color", Palette.WARN)
		AudioManager.play_sfx("error")
		_shake(_right_buttons[index])
		_flash_wrong(_right_buttons[index])
		return
	_matched[_selected_left] = true
	_hint_label.text = ""
	var line := Line2D.new()
	line.add_point(_left_buttons[_selected_left].position + Vector2(BTN_W, BTN_H * 0.5))
	line.add_point(_right_buttons[index].position + Vector2(0, BTN_H * 0.5))
	line.width = 3.0
	line.default_color = Color("#B8E62E")
	add_child(line)
	_lines.append(line)
	_lines_drawn += 1
	_left_buttons[_selected_left].disabled = true
	_right_buttons[index].disabled = true
	_selected_left = -1
	if _lines_drawn >= _pairs.size():
		AudioManager.play_sfx("success")
		solved.emit()


func _shake(btn: Button) -> void:
	var base := btn.position
	var tw := create_tween()
	for i in 4:
		tw.tween_property(btn, "position", base + Vector2(6 if i % 2 == 0 else -6, 0), 0.05)
	tw.tween_property(btn, "position", base, 0.05)


## 连错短闪（美术口径：连错 #E85C8A 闪 0.3s）
func _flash_wrong(btn: Button) -> void:
	var tw := create_tween()
	tw.tween_property(btn, "modulate", Color("#E85C8A"), 0.15)
	tw.tween_property(btn, "modulate", Color.WHITE, 0.15)
