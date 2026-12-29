extends Control
## 章节卡 → 结语 → 下一章 衔接动效（可 seek）· **宣传片用**
## 产品内章末滚屏是 chapter_points.gd（8 行、3.3s/条、26.4s），节拍不在这里改。
## 时间线（秒，从章节卡出现起算；N = 行数，READ_PER_LINE = 每行停读时长）：
##   0.00–1.60          章节卡静置（标题 = 该章 head 行；右下「任意键继续」呼吸）
##   1.60–1.95          黑场过渡 0.35s（卡淡出 + 黑压上来，中间不出现空白帧）
##   1.95–1.95+N×READ   结语块整体上浮 60px，读完即停（不是滚字幕，块一直在画面内）
##   之后 0.60s         字先退干净（0–0.42），下一章底图后进（0.42–1.0）
## 用法：add_child 后 build_into(page, next_bg) 再逐帧 _apply(t)；或 play(next_bg)。

const W := 1280.0
const H := 720.0
const BG := Color("#05080F")
const DATA := "res://data/chapter_closing.json"

const T_KEY := 1.60
const T_BLACK_END := 1.95
const FADE_LEN := 0.60
const READ_PER_LINE := 1.20       # 宣传片里每行 ~16 字，1.2s 读得完（产品内是 3.3s）
const MAX_LINES_CAP := 4

const CARD_SUB := "菌邻城下 · 断代纪事"
const LINE_GAP := 64.0
const SCROLL_FONT := 28
const CARD_SUB_FONT := 16
const BLOCK_RISE := 60.0          # 结语块整体上浮距离
const BLOCK_CENTER_Y := 360.0

@export var chapter_id := "ch1"
@export var max_lines := 3

var _card: Control
var _scroll: Control
var _black: ColorRect
var _next: TextureRect
var _line_labels: Array[Control] = []
var _card_title := ""
var _lines: Array = []            # [{text}]（card 字段不再上屏，见 Chief 11-01 口径）
var _t := 0.0
var _live := false
var _finished := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func t_scroll_end() -> float:
	return T_BLACK_END + float(_lines.size()) * READ_PER_LINE


func t_fade_end() -> float:
	return t_scroll_end() + FADE_LEN


func _load_lines() -> void:
	_lines.clear()
	_card_title = ""
	var f := FileAccess.open(DATA, FileAccess.READ)
	if f == null:
		push_warning("chapter_transition: 读不到 %s" % DATA)
		return
	var root = JSON.parse_string(f.get_as_text())
	if typeof(root) != TYPE_DICTIONARY:
		return
	var ch: Dictionary = root.get("chapters", {}).get(chapter_id, {})
	var n := clampi(max_lines, 1, MAX_LINES_CAP)
	for item in ch.get("lines", []):
		if item.get("head", false):
			_card_title = String(item.get("text", ""))
			continue
		if _lines.size() < n:
			_lines.append({"text": String(item.get("text", ""))})
	if _card_title == "":
		_card_title = String(ch.get("chapter_title", ""))


func play(next_bg: Texture2D = null) -> void:
	_live = true
	var page := Control.new()
	page.size = Vector2(W, H)
	add_child(page)
	_build(page, next_bg)
	resized.connect(_fit.bind(page))
	_fit(page)
	_apply(0.0)


func _fit(page: Control) -> void:
	var s: float = minf(size.x / W, size.y / H)
	page.scale = Vector2(s, s)
	page.position = Vector2((size.x - W * s) * 0.5, (size.y - H * s) * 0.5)


func build_into(page: Control, next_bg: Texture2D = null) -> void:
	_build(page, next_bg)


func _build(page: Control, next_bg: Texture2D) -> void:
	_load_lines()
	var bg := ColorRect.new()
	bg.color = BG
	bg.size = Vector2(W, H)
	page.add_child(bg)

	# 下一章底图：一开始 alpha 0，最后 0.6s 浮上来，保证没有空白帧
	_next = TextureRect.new()
	_next.texture = next_bg
	_next.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_next.stretch_mode = TextureRect.STRETCH_SCALE
	_next.size = Vector2(W, H)
	_next.modulate.a = 0.0
	page.add_child(_next)

	# 章节卡
	_card = Control.new()
	_card.size = Vector2(W, H)
	page.add_child(_card)
	var title := _label(_card_title, 44, Color("#EDEFF2"), 6, true)
	title.size = Vector2(W, 60)
	title.position = Vector2(0, 300)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_child(title)
	var sub := _label(CARD_SUB, CARD_SUB_FONT, Color("#8FA3B8"), 4)
	sub.size = Vector2(W, 28)
	sub.position = Vector2(0, 372)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_card.add_child(sub)
	var hint := _label("任意键继续", 14, Color("#8FA3B8"), 2)
	hint.size = Vector2(200, 24)
	hint.position = Vector2(W - 260, H - 60)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint.name = "SkipHint"
	_card.add_child(hint)

	# 结语块：正文 28 号，行末不挂任何括号小字
	_scroll = Control.new()
	_scroll.size = Vector2(W, H)
	_scroll.modulate.a = 0.0
	page.add_child(_scroll)
	for i in _lines.size():
		var row := Control.new()
		row.size = Vector2(W, 44)
		_scroll.add_child(row)
		# 屏幕上不再出现行末括号小字，来源留在图鉴卡里承载。
		var rt := RichTextLabel.new()
		rt.bbcode_enabled = true
		rt.fit_content = false
		rt.scroll_active = false
		rt.size = Vector2(W, 44)
		rt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART   # 关掉时 [center] 不生效（段落没有版心宽度）
		rt.add_theme_font_override("normal_font", _font(1, false))
		rt.add_theme_font_override("bold_font", _font(1, true))
		rt.add_theme_font_size_override("normal_font_size", SCROLL_FONT)
		rt.add_theme_font_size_override("bold_font_size", SCROLL_FONT)
		rt.add_theme_color_override("default_color", Color("#EDEFF2"))
		rt.text = "[center]%s[/center]" % String(_lines[i]["text"])
		row.add_child(rt)
		_line_labels.append(rt)

	# 黑场（过渡时压上来）
	_black = ColorRect.new()
	_black.color = Color(0, 0, 0, 0)
	_black.size = Vector2(W, H)
	page.add_child(_black)


func _block_top(eased: float) -> float:
	var block_h := float(maxi(_lines.size() - 1, 0)) * LINE_GAP + 44.0
	var rest := BLOCK_CENTER_Y - block_h * 0.5
	return lerpf(rest + BLOCK_RISE, rest, eased)


func _place_rows(top: float) -> void:
	for i in _line_labels.size():
		_line_labels[i].get_parent().position.y = top + float(i) * LINE_GAP


# ============================ 时间求值 ============================

func _apply(t: float) -> void:
	_t = t
	var black_a := 0.0
	var s_end := t_scroll_end()

	if t < T_KEY:
		_card.modulate.a = 1.0
		var hint := _card.get_node_or_null("SkipHint")
		if hint != null:
			hint.modulate.a = 0.35 + 0.35 * (0.5 - 0.5 * cos(TAU * t / 1.2))
		_place_rows(_block_top(0.0))
	elif t < s_end:
		var k := clampf((t - T_KEY) / (T_BLACK_END - T_KEY), 0.0, 1.0)
		_card.modulate.a = clampf(1.0 - k * 2.0, 0.0, 1.0)
		black_a = clampf(k * 1.6, 0.0, 1.0) * (1.0 - clampf((k - 0.7) / 0.3, 0.0, 1.0))
		_scroll.modulate.a = clampf((t - T_KEY - 0.25) / 0.25, 0.0, 1.0)
		var sp := clampf((t - T_BLACK_END) / (s_end - T_BLACK_END), 0.0, 1.0)
		_place_rows(_block_top(sin(sp * PI * 0.5)))   # ease-out：先动后稳，后半段静读
	else:
		_card.modulate.a = 0.0
		var f := clampf((t - s_end) / FADE_LEN, 0.0, 1.0)
		_scroll.modulate.a = 1.0 - clampf(f / 0.42, 0.0, 1.0)
		_next.modulate.a = clampf((f - 0.42) / 0.58, 0.0, 1.0)
		_place_rows(_block_top(1.0))

	_black.color.a = black_a


func _process(delta: float) -> void:
	if not _live or _finished:
		return
	_t += delta
	_apply(_t)
	if _t >= t_fade_end():
		_finished = true
		print("CHTRANS_STATE done chapter=%s lines=%d elapsed=%.2f" % [chapter_id, _lines.size(), _t])


## 任意键：把时间推到 T_KEY，交给黑场段（结语段不再可跳）
func press() -> void:
	if _live and _t < T_KEY:
		_t = T_KEY


func _input(event: InputEvent) -> void:
	var pressed := false
	if event is InputEventKey:
		pressed = event.pressed and not event.echo
	elif event is InputEventMouseButton:
		pressed = event.pressed
	if pressed:
		press()


func _font(spacing: int, bold: bool) -> Font:
	var base: Font = get_theme_font("font", "Label")
	if base == null:
		base = ThemeDB.fallback_font
	var fv := FontVariation.new()
	fv.base_font = base
	fv.spacing_glyph = spacing
	if bold:
		fv.variation_embolden = 0.5
	return fv


func _label(text: String, size_px: int, color: Color, spacing: int, bold: bool = false) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_override("font", _font(spacing, bold))
	lab.add_theme_font_size_override("font_size", size_px)
	lab.add_theme_color_override("font_color", color)
	return lab
