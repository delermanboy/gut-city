class_name HotspotLayer
extends Control
## 点击热点组件：在对话/场景上铺可点区域，点完所有必需热点才放行。
## 数据格式（节点字段 hotspots / action: hotspot 适配后）见 docs/tech/interaction_format.md：
## [{id, rect:[x,y,w,h], label, text, required=true, on_click:{effects:{...}}}]
##
## 视觉（美术 §7 + 美术师 10-31 升级点）：锚点上画 3px 圆头环，环下挂深底 60% 小标签牌；
## 点过的热点转 #B8E62E 并禁用，必要时把台词用气泡弹出来（可操作 → 可见结果）。

signal hotspot_clicked(id: String)
signal all_required_clicked()

const RING_COLOR := Color("#FFD54F")
const DONE_COLOR := Color("#B8E62E")
## 美术 §7：环外 8% 深色外晕，琥珀底图上黄环才不会隐身
const OUTER_GLOW := Color(0.043, 0.071, 0.125, 0.08)
## 立绘区（x ≥ 该值）：环和标签牌降到 0.85，人物永远是画面主角
const CHARACTER_ZONE_X := 680.0
const OVER_CHARACTER_ALPHA := 0.85
const BUBBLE_WIDTH := 404.0
const BUBBLE_LINE_H := 24.0
## 气泡每行字数（中文按 17px 字号、404px 宽排版）
const BUBBLE_CHARS_PER_LINE := 21
## 气泡与环底的距离：要让开环下方的小标签牌（约 28px 高 + 6px 间隙）
const CHIP_CLEARANCE := 40.0

var _spots: Dictionary = {}
var _chips: Dictionary = {}
var _required: Dictionary = {}
var _clicked: Dictionary = {}
var _pulse_tween: Tween
var _bubble: PanelContainer
var _bubble_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func setup(spots: Array) -> void:
	for child in get_children():
		if child == _bubble:
			continue
		child.queue_free()
	if _bubble != null:
		_bubble.visible = false
	_spots.clear()
	_chips.clear()
	_required.clear()
	_clicked.clear()
	for raw in spots:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var spot: Dictionary = raw
		var spot_id := str(spot.get("id", ""))
		if spot_id == "":
			continue
		var rect := _rect_of(spot.get("rect", [0, 0, 120, 120]))
		var ring_btn := _make_ring(spot_id, rect)
		ring_btn.pressed.connect(_on_spot_pressed.bind(spot_id, spot))
		add_child(ring_btn)
		var chip := _make_chip(str(spot.get("label", "查看")), rect)
		add_child(chip)
		# 落在立绘上的热点让一点，别抢角色
		if rect.position.x + rect.size.x * 0.5 >= CHARACTER_ZONE_X:
			ring_btn.modulate.a = OVER_CHARACTER_ALPHA
			chip.modulate.a = OVER_CHARACTER_ALPHA
		_spots[spot_id] = ring_btn
		_chips[spot_id] = chip
		if bool(spot.get("required", true)):
			_required[spot_id] = true
	_pulse()


func _rect_of(raw: Variant) -> Rect2:
	if typeof(raw) != TYPE_ARRAY:
		return Rect2(0, 0, 120, 120)
	var arr: Array = raw
	if arr.size() < 4:
		return Rect2(0, 0, 120, 120)
	return Rect2(float(arr[0]), float(arr[1]), float(arr[2]), float(arr[3]))


## 圆头环：圆形描边，不显示文字（文字挂在小标签牌上）
func _make_ring(spot_id: String, rect: Rect2) -> Button:
	var button := Button.new()
	button.name = "Hotspot_%s" % spot_id
	button.position = rect.position
	button.size = rect.size
	button.text = ""
	button.flat = false
	button.add_theme_stylebox_override("normal", _ring_style(Color(0.02, 0.04, 0.08, 0.42)))
	var hover := _ring_style(Color(0.05, 0.09, 0.14, 0.62))
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", hover)
	return button


func _ring_style(bg: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = RING_COLOR
	style.set_border_width_all(3)
	# 美术 §7：环外一圈 8% 深色外晕（琥珀/浅底图上保住识别度）
	style.shadow_color = OUTER_GLOW
	style.shadow_size = 8
	# 半径取大值即为圆环（矩形 1:1 时是正圆）
	style.set_corner_radius_all(256)
	return style


## 环下方的小标签牌：深底 60% + 白字，不拦点击
func _make_chip(text: String, rect: Rect2) -> Label:
	var chip := Label.new()
	chip.name = "Chip"
	chip.text = text
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_font_size_override("font_size", 15)
	chip.add_theme_color_override("font_color", Palette.MICRO_TEXT)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.04, 0.08, 0.72)
	style.set_corner_radius_all(6)
	style.content_margin_left = 10.0
	style.content_margin_right = 10.0
	style.content_margin_top = 4.0
	style.content_margin_bottom = 4.0
	chip.add_theme_stylebox_override("normal", style)
	chip.size = chip.get_combined_minimum_size()
	var x := rect.position.x + rect.size.x * 0.5 - chip.size.x * 0.5
	x = clampf(x, 8.0, maxf(8.0, size.x - chip.size.x - 8.0))
	chip.position = Vector2(x, rect.position.y + rect.size.y + 6.0)
	return chip


func clicked_ids() -> Array[String]:
	var out: Array[String] = []
	for key in _clicked.keys():
		out.append(str(key))
	return out


func is_done() -> bool:
	for spot_id in _required.keys():
		if not _clicked.has(spot_id):
			return false
	return true


func _on_spot_pressed(spot_id: String, spot: Dictionary) -> void:
	if _clicked.has(spot_id):
		return
	_clicked[spot_id] = true
	var button: Button = _spots.get(spot_id)
	if button != null:
		# 命中态只留「环转绿 + 禁用」：不填色，否则会变成一块绿色圆盘压住场景
		var done := _ring_style(Color(0.02, 0.04, 0.08, 0.0))
		done.border_color = DONE_COLOR
		# disabled 也要用同一套「已完成」样式：否则 Godot 会套主题里的灰色禁用框（美术师看到的灰框就是这个）
		button.add_theme_stylebox_override("normal", done)
		button.add_theme_stylebox_override("hover", done)
		button.add_theme_stylebox_override("disabled", done)
		button.disabled = true
	# 玩家已经知道能点了：停掉呼吸，免得点开的台词被脉动压到 50% 透明度
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	modulate.a = 1.0
	var effects: Variant = spot.get("on_click", {})
	if typeof(effects) == TYPE_DICTIONARY and (effects as Dictionary).has("effects"):
		GameState.apply_effects(effects["effects"])
	# 热点里的台词必须让玩家看见（可操作 → 可见结果）
	var text := str(spot.get("text", ""))
	if text != "" and button != null:
		_show_bubble(text, button)
	hotspot_clicked.emit(spot_id)
	if is_done():
		all_required_clicked.emit()


## 点击后在热点下方弹台词气泡（手动折行 + 定宽定高，避免自动换行把面板撑爆）
func _show_bubble(text: String, anchor: Button) -> void:
	if _bubble == null:
		_bubble = PanelContainer.new()
		_bubble.name = "HotspotBubble"
		_bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_bubble.z_index = 2
		var style := StyleBoxFlat.new()
		style.bg_color = Color(0.02, 0.04, 0.08, 0.92)
		style.border_color = RING_COLOR
		style.set_border_width_all(1)
		style.set_corner_radius_all(8)
		style.content_margin_left = 14.0
		style.content_margin_right = 14.0
		style.content_margin_top = 10.0
		style.content_margin_bottom = 10.0
		_bubble.add_theme_stylebox_override("panel", style)
		_bubble_label = Label.new()
		_bubble_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		_bubble_label.add_theme_font_size_override("font_size", 17)
		_bubble_label.add_theme_color_override("font_color", Palette.MICRO_TEXT)
		_bubble.add_child(_bubble_label)
		add_child(_bubble)
	var wrapped := _wrap_text(text, BUBBLE_CHARS_PER_LINE)
	_bubble_label.text = wrapped
	var lines := wrapped.split("\n").size()
	var box := Vector2(BUBBLE_WIDTH + 28.0, lines * BUBBLE_LINE_H + 20.0)
	_bubble.size = box
	var pos := anchor.position + Vector2((anchor.size.x - box.x) * 0.5, anchor.size.y + CHIP_CLEARANCE)
	pos.x = clampf(pos.x, 20.0, maxf(20.0, size.x - box.x - 20.0))
	pos.y = clampf(pos.y, 20.0, maxf(20.0, size.y - box.y - 20.0))
	_bubble.position = pos
	_bubble.visible = true


static func _wrap_text(text: String, per_line: int) -> String:
	var out := ""
	var count := 0
	for i in text.length():
		var ch := text.substr(i, 1)
		if ch == "\n":
			out += ch
			count = 0
			continue
		out += ch
		count += 1
		if count >= per_line:
			out += "\n"
			count = 0
	return out


## 未点的热点做呼吸提示（美术口径：0.5↔1.0 / 1.2s），避免玩家不知道要点
func _pulse() -> void:
	if _pulse_tween != null and _pulse_tween.is_valid():
		_pulse_tween.kill()
	modulate.a = 1.0
	_pulse_tween = create_tween().set_loops()
	_pulse_tween.tween_property(self, "modulate:a", 0.5, 1.2).from(1.0)
	_pulse_tween.tween_property(self, "modulate:a", 1.0, 1.2)
