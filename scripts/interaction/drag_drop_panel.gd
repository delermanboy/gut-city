class_name DragDropPanel
extends Control
## 拖拽投放组件：把底物卡拖到发酵区/油槽，投放位置决定产物。
## 数据格式（节点字段 drag_drop）：
## {prompt, cards:[{id,label}], zones:[{id,label,accepts:[card ids]}]}
## zones[].accepts 为空表示接受任意卡。

signal solved()
signal card_placed(card_id: String, zone_id: String)


class DragCard extends PanelContainer:
	var card_id := ""
	var card_label := ""

	func _get_drag_data(_pos: Vector2) -> Variant:
		var preview := PanelContainer.new()
		var label := Label.new()
		label.text = card_label
		label.add_theme_font_size_override("font_size", 18)
		preview.add_child(label)
		preview.modulate = Color(1, 1, 1, 0.9)
		set_drag_preview(preview)
		return {"card_id": card_id, "label": card_label}


class DropZone extends PanelContainer:
	var zone_id := ""
	var accepts: Array = []
	var matched: Dictionary = {}
	signal received(card_id: String, zone_id: String)

	func _can_drop_data(_pos: Vector2, data: Variant) -> bool:
		if typeof(data) != TYPE_DICTIONARY:
			return false
		var card_id := str((data as Dictionary).get("card_id", ""))
		if card_id == "":
			return false
		return accepts.is_empty() or accepts.has(card_id)

	func _drop_data(_pos: Vector2, data: Variant) -> void:
		var card_id := str((data as Dictionary).get("card_id", ""))
		matched[card_id] = true
		received.emit(card_id, zone_id)


var _cards: Array[DragCard] = []
var _zones: Array[DropZone] = []
var _required_cards := 0
var _placed: Dictionary = {}
var _prompt: Label
var _hint: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_prompt = Label.new()
	_prompt.position = Vector2(60, 20)
	_prompt.add_theme_font_size_override("font_size", 22)
	_prompt.add_theme_color_override("font_color", Palette.MICRO_TEXT)
	add_child(_prompt)
	_hint = Label.new()
	_hint.position = Vector2(60, 560)
	_hint.add_theme_font_size_override("font_size", 18)
	_hint.add_theme_color_override("font_color", Palette.WARN)
	add_child(_hint)


func setup(data: Dictionary) -> void:
	for child in get_children():
		if child != _prompt and child != _hint:
			child.queue_free()
	_cards.clear()
	_zones.clear()
	_placed.clear()
	_prompt.text = str(data.get("prompt", "把底物拖到对应的槽位"))
	var cards: Array = data.get("cards", [])
	var zones: Array = data.get("zones", [])
	_required_cards = cards.size()
	for i in cards.size():
		var card: Dictionary = cards[i]
		var node := DragCard.new()
		node.card_id = str(card.get("id", "card%d" % i))
		node.card_label = str(card.get("label", node.card_id))
		node.position = Vector2(60 + i * 190, 120)
		node.custom_minimum_size = Vector2(170, 120)
		node.size = Vector2(170, 120)
		var label := Label.new()
		label.text = node.card_label
		label.add_theme_font_size_override("font_size", 18)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		node.add_child(label)
		# 可选语义竖条（美术口径 §7）：用 StyleBox 左边框画（PanelContainer 会把子控件拉伸填满，不能塞 ColorRect）
		var accent := str(card.get("accent", ""))
		if accent != "":
			var style := StyleBoxFlat.new()
			style.bg_color = Color(0.05, 0.08, 0.13, 0.95)
			style.set_border_width_all(1)
			style.border_width_left = 6
			style.border_color = Color(accent)
			style.set_corner_radius_all(8)
			style.content_margin_left = 12.0
			node.add_theme_stylebox_override("panel", style)
		add_child(node)
		_cards.append(node)
	for i in zones.size():
		var zone: Dictionary = zones[i]
		var node := DropZone.new()
		node.zone_id = str(zone.get("id", "zone%d" % i))
		node.accepts = zone.get("accepts", [])
		node.position = Vector2(60 + i * 300, 320)
		node.custom_minimum_size = Vector2(260, 180)
		node.size = Vector2(260, 180)
		var label := Label.new()
		label.text = str(zone.get("label", node.zone_id))
		label.add_theme_font_size_override("font_size", 20)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		node.add_child(label)
		# 美术口径 §7：发酵区 #7FE8D8 / 油槽 #C9862E，悬停填充 20% → 35%
		var zone_color := Color("#7FE8D8")
		if node.zone_id.contains("oil"):
			zone_color = Color("#C9862E")
		var style := StyleBoxFlat.new()
		style.bg_color = Color(zone_color.r, zone_color.g, zone_color.b, 0.20)
		style.border_color = zone_color
		style.set_border_width_all(2)
		style.set_corner_radius_all(12)
		var hover_style: StyleBoxFlat = style.duplicate()
		hover_style.bg_color.a = 0.35
		node.add_theme_stylebox_override("panel", style)
		node.mouse_entered.connect(func(): node.add_theme_stylebox_override("panel", hover_style))
		node.mouse_exited.connect(func(): node.add_theme_stylebox_override("panel", style))
		node.received.connect(_on_zone_received)
		add_child(node)
		_zones.append(node)


func _on_zone_received(card_id: String, zone_id: String) -> void:
	if _placed.has(card_id):
		return
	_placed[card_id] = zone_id
	card_placed.emit(card_id, zone_id)
	for card in _cards:
		if card.card_id == card_id:
			card.modulate = Color(0.72, 0.9, 0.18, 0.9)
			card.mouse_filter = Control.MOUSE_FILTER_IGNORE
			# 吸附：卡直接落进槽位中心，读作「补上了」而不是「拖过去了」
			for zone in _zones:
				if zone.zone_id == zone_id:
					var tw := create_tween()
					tw.tween_property(card, "position",
						zone.position + (zone.size - card.size) * 0.5, 0.18)
					break
	if _placed.size() >= _required_cards:
		_hint.text = "投放完成"
		AudioManager.play_sfx("success")
		solved.emit()
	else:
		_hint.text = "已投放 %d / %d" % [_placed.size(), _required_cards]
