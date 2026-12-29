class_name DocMenuList
extends VBoxContainer
## 纵向菜单（UI 设计系统 v2 §6 · 替代横排按钮组）
## 主项 40 号唯一亮色 / 次项 26 / 再次 16；行距 56；hover 左侧插 2px 竖线。
## 用法：new + setup([{"id": "new", "text": "开始", "size": 40, "enabled": true}, ...])
## 信号：selected(id)

signal selected(id: String)

const ROW_H := 56.0
const SIZES := {"primary": 40, "secondary": 26, "tertiary": 16}

var _rows: Dictionary = {}


func setup(items: Array) -> void:
	for child in get_children():
		child.queue_free()
	_rows.clear()
	add_theme_constant_override("separation", 8)
	for item in items:
		var row: Dictionary = item
		var id := str(row.get("id", ""))
		var kind := str(row.get("kind", "secondary"))
		var size_px := int(row.get("size", SIZES.get(kind, 26)))
		var btn := Button.new()
		btn.name = "Menu_" + id
		btn.text = str(row.get("text", id))
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, ROW_H)
		btn.disabled = not bool(row.get("enabled", true))
		btn.add_theme_font_size_override("font_size", size_px)
		# 主项是唯一亮色（青绿），其余灰阶——颜色只表态
		var base_color := Color("#B8E62E") if kind == "primary" else Color("#ECEFF1")
		var hover_color := Color("#FFFFFF")
		btn.add_theme_color_override("font_color", base_color)
		btn.add_theme_color_override("font_hover_color", hover_color)
		btn.add_theme_color_override("font_focus_color", hover_color)
		btn.add_theme_color_override("font_disabled_color", Color(0.56, 0.64, 0.68, 0.45))
		btn.add_theme_stylebox_override("normal", _row_style(false, false))
		btn.add_theme_stylebox_override("hover", _row_style(true, false))
		btn.add_theme_stylebox_override("pressed", _row_style(true, true))
		btn.add_theme_stylebox_override("focus", _row_style(false, false, true))
		btn.add_theme_stylebox_override("disabled", _row_style(false, false))
		btn.pressed.connect(func() -> void: selected.emit(id))
		add_child(btn)
		_rows[id] = btn


## 无圆角、无底色；hover/焦点左侧 2px 竖线（焦点警示黄，hover 青绿）
func _row_style(hover: bool, pressed: bool, focus: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.04 if hover else 0.0)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 18.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	if hover or pressed or focus:
		sb.border_width_left = 2
		sb.border_color = Color("#FFD54F") if focus else Color("#B8E62E")
	return sb


func row(id: String) -> Button:
	return _rows.get(id, null)


func set_row_enabled(id: String, enabled: bool) -> void:
	var btn: Button = _rows.get(id, null)
	if btn != null:
		btn.disabled = not enabled
