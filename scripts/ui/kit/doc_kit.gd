class_name DocKit
extends RefCounted
## 文牍风组件库（UI 设计系统 v2 §6）——替代 Card / Pill / Badge / Chip。
## 只做七种「文牍零件」：Rule / Label / Number / Row / Stamp / Specimen / Tick。
## 约定：零件不带圆角容器；颜色只表态（红=断代危险，琥珀=油糖，青绿=增益，青=数据）；
## 所有尺寸走 8px 栅格，字号只用 64/40/26/22/16。

const BG := Color("#070C16")
const INK := Color("#ECEFF1")
const INK_2 := Color("#8FA3B8")
const LINE := Color("#24365C")
const DANGER := Color("#E85C8A")
const OIL := Color("#C9862E")
const GAIN := Color("#B8E62E")
const DATA := Color("#4EC9E8")

const SIZE_DISPLAY := 64
const SIZE_TITLE := 40
const SIZE_SECTION := 26
const SIZE_BODY := 22
const SIZE_NOTE := 16

const ROW_H := 48.0
const RULE_W := 1.0


static var _base_font: Font = null


static func _font_base() -> Font:
	if _base_font != null:
		return _base_font
	var path := "res://assets/fonts/NotoSansSC-Regular.otf"
	# 字体也走 ResourceLoader：导出包里 .otf 被导入成 .fontdata，裸 otf 不在包里，
	# FileAccess.file_exists() 在玩家机器上恒 false → 静默掉回 fallback（中文变豆腐块）。
	if ResourceLoader.exists(path):
		var loaded: Resource = load(path)
		if loaded is Font:
			_base_font = loaded
	if _base_font == null:
		_base_font = ThemeDB.fallback_font
	return _base_font


static func _spaced_font(size_px: int, spacing: int) -> FontVariation:
	var variation := FontVariation.new()
	variation.base_font = _font_base()
	variation.spacing_glyph = spacing
	return variation


## Rule：1px 分栏/分隔线，不带圆角
static func rule(length: float, vertical: bool = false, color: Color = LINE) -> ColorRect:
	var r := ColorRect.new()
	r.color = color
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.custom_minimum_size = Vector2(RULE_W, length) if vertical else Vector2(length, RULE_W)
	r.size = r.custom_minimum_size
	return r


## Label：栏目标签（16px，字距 +2，次要灰）
static func column_label(text: String, color: Color = INK_2) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", SIZE_NOTE)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", _spaced_font(SIZE_NOTE, 2))
	return l


## 小字注脚（16px，字距 +1，不抢主次）
static func note(text: String, color: Color = INK_2) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", SIZE_NOTE)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", _spaced_font(SIZE_NOTE, 1))
	return l


## 正文/条目名（22px）
static func body(text: String, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", SIZE_BODY)
	l.add_theme_color_override("font_color", color)
	return l


## 小节标题（26px）
static func section(text: String, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", SIZE_SECTION)
	l.add_theme_color_override("font_color", color)
	return l


## 页面标题（40px，字距 -1）
static func title(text: String, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", SIZE_TITLE)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", _spaced_font(SIZE_TITLE, -1))
	return l


## Number：大号数字当图形用，带单位小字（如「4 种」）
static func number(value_text: String, unit: String = "", color: Color = INK, size_px: int = SIZE_DISPLAY) -> Control:
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.alignment = BoxContainer.ALIGNMENT_BEGIN
	var num := Label.new()
	num.text = value_text
	num.add_theme_font_size_override("font_size", size_px)
	num.add_theme_color_override("font_color", color)
	num.add_theme_font_override("font", _spaced_font(size_px, -2))
	box.add_child(num)
	if unit != "":
		var u := Label.new()
		u.text = unit
		u.add_theme_font_size_override("font_size", SIZE_NOTE)
		u.add_theme_color_override("font_color", INK_2)
		u.size_flags_vertical = Control.SIZE_SHRINK_END
		u.add_theme_font_override("font", _spaced_font(SIZE_NOTE, 2))
		box.add_child(u)
	return box


## Row：账本行（左名右值，行高 48，底部分隔线）
static func row(left_text: String, right_text: String, color: Color = INK, right_color: Color = INK_2) -> Control:
	var wrap := Control.new()
	wrap.custom_minimum_size = Vector2(0, ROW_H)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := body(left_text, color)
	l.position = Vector2(0, (ROW_H - 28) * 0.5)
	wrap.add_child(l)
	var r := body(right_text, right_color)
	r.position = Vector2(0, (ROW_H - 28) * 0.5)
	r.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r.anchor_right = 1.0
	r.offset_right = 0
	wrap.add_child(r)
	var rule_line := rule(1.0)
	rule_line.position = Vector2(0, ROW_H - 1)
	rule_line.anchor_right = 1.0
	wrap.add_child(rule_line)
	wrap.resized.connect(func() -> void:
		rule_line.size.x = wrap.size.x
		r.size.x = wrap.size.x)
	return wrap


## Stamp：朱印（断代/灾报），轻旋转 + 半透明磨损感
static func stamp(text: String, color: Color = DANGER, size_px: int = SIZE_NOTE) -> Control:
	var wrap := Control.new()
	wrap.custom_minimum_size = Vector2(96, 40)
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.position = Vector2(4, 4)
	frame.size = Vector2(88, 32)
	frame.pivot_offset = frame.size * 0.5
	frame.rotation_degrees = -1.5
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = color
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(0)
	frame.add_theme_stylebox_override("panel", sb)
	wrap.add_child(frame)
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", _spaced_font(size_px, 2))
	l.size = Vector2(88, 32)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	frame.add_child(l)
	# 磨损：叠一层低透明度噪点，让印面不干净
	var wear := DocPaper.grain_texture(0.10)
	if wear != null:
		var wear_rect := TextureRect.new()
		wear_rect.texture = wear
		wear_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		wear_rect.stretch_mode = TextureRect.STRETCH_TILE
		wear_rect.size = Vector2(88, 32)
		wear_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(wear_rect)
	return wrap


## Specimen：标本框（细线双框 + 右下编号）
static func specimen(size: Vector2, code: String = "", body: Control = null) -> Control:
	var wrap := Control.new()
	wrap.custom_minimum_size = size
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var outer := Panel.new()
	outer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	outer.size = size
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = LINE
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)
	outer.add_theme_stylebox_override("panel", sb)
	wrap.add_child(outer)
	var inner := Panel.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.position = Vector2(6, 6)
	inner.size = size - Vector2(12, 12)
	var sb2 := StyleBoxFlat.new()
	sb2.bg_color = Color(0, 0, 0, 0)
	sb2.border_color = Color(LINE.r, LINE.g, LINE.b, 0.55)
	sb2.set_border_width_all(1)
	sb2.set_corner_radius_all(0)
	inner.add_theme_stylebox_override("panel", sb2)
	wrap.add_child(inner)
	if body != null:
		body.position = Vector2(10, 10)
		body.size = size - Vector2(20, 20)
		wrap.add_child(body)
	if code != "":
		var c := note(code)
		c.position = Vector2(size.x - 96, size.y - 28)
		c.size = Vector2(88, 22)
		c.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		wrap.add_child(c)
	return wrap


## Tick：刻度（短线 + 数值），三桥/设置用
static func tick(value_text: String, unit: String = "", active: bool = true) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	var bar := ColorRect.new()
	bar.color = DATA if active else LINE
	bar.custom_minimum_size = Vector2(2, 16 if active else 10)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(bar)
	var l := note(value_text + ("" if unit == "" else " " + unit), INK if active else INK_2)
	box.add_child(l)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	return box
