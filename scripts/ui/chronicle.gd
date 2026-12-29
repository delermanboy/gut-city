extends Control
## 城志页（GDD v4 §B）· v2 文牍风生产版。
## 身份隐喻：官署账本——双栏对开、线代替框、朱印断代、墓志行。
## 数据：GameState.colony_report()（数字/菌种名/断代记录/失误全来自真实存档）
## 文案：res://data/ui_chronicle.json（UI 层文案，改文案不动代码）
## 版式：docs/art/城志页-视觉规格-v2.md；设计系统：docs/UI设计系统-v2-文牍风.md
## 截图（真实窗口，勿 --headless）：
##   godot --path . res://scenes/Chronicle.tscn -- --chronicle-demo --chronicle-shot=docs/tech/chronicle.png

const UI_PATH := "res://data/ui_chronicle.json"
const BG := Color("#070C16")
const LINE := Color("#24365C")
const TEXT := Color("#ECEFF1")
const SUB := Color("#8FA3B8")
const GOOD := Color("#B8E62E")
const INFO := Color("#4EC9E8")
const BAD := Color("#E85C8A")
const BODY := Color("#0B1118")
const DEAD_BODY := Color("#10161F")

# 字体层：标题/大字/头像单字用宋体 Bold（OFL，与 Noto 同许可）+ 字距；正文仍走主题黑体
const FONT_SERIF_BOLD := "res://assets/fonts/NotoSerifSC-Bold.otf"
const FONT_SANS_BOLD := "res://assets/fonts/NotoSansSC-Bold.otf"
var _font_head: Font = null      # 题头 40（字距 1px ≈ 2.5%）
var _font_display: Font = null   # 64 大字 / 头像单字（字距 2px ≈ 3%）
var _font_avatar: Font = null    # 头像单字用基础宋体（单字无需字距）

# 纵向节奏（1280×720 设计空间，全部 4/8 的倍数）
const Y_HEAD := 36.0        # kicker
const Y_TITLE := 60.0       # 页标题 40
const Y_STAT := 132.0       # 64 档大字（全屏唯一）
const Y_RULE_TOP := 224.0
const Y_COL_HEAD := 244.0   # 双栏栏头 22
const Y_COL_NOTE := 276.0   # 栏注 16
const Y_ROWS := 308.0       # 行区起点
const Y_RULE_MID := 560.0   # 上下带分隔
const Y_BAND_HEAD := 580.0  # 下带节头 16
const Y_BAND_ROWS := 608.0  # 下带单行行距 38

var _ui: Dictionary = {}
var _report: Dictionary = {}
var _shot_path := ""


func _ready() -> void:
	_ui = _load_ui()
	var demo := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--chronicle-demo":
			demo = true
		elif arg.begins_with("--chronicle-shot="):
			_shot_path = arg.trim_prefix("--chronicle-shot=")
	if demo:
		_seed_demo()
	_report = GameState.colony_report()
	_build_fonts()
	_build()
	if _shot_path != "":
		_shot()


## 仅截图/联调用：把一局「喂过料、断过代、踩过坑」的样子灌进当前状态（不改正式存档字段语义）
func _seed_demo() -> void:
	GameState.colony_reset()
	GameState.chapter_title = "第一章 油雨"
	GameState.colony_apply_meal({
		"fibers": {"inulin": 6, "beta_glucan": 4, "pectin": 2, "oil_drop": 3},
		"species": {"shuangqi": 6, "dingding": 8, "ani": 4, "daai": 3},
		"rounds": 3,
		"diversity_delta": 8,
	})
	GameState.log_mistake("immune_out_of_band", "免疫越界")
	GameState.colony_extinct("daai", "三桥评级 B")


## 宋体 Bold + FontVariation 字距（2–4% 口径）；宋体缺失时退回黑体 Bold，不阻塞场景
func _build_fonts() -> void:
	var base: Font = load(FONT_SERIF_BOLD) if ResourceLoader.exists(FONT_SERIF_BOLD, "FontFile") else load(FONT_SANS_BOLD)
	_font_avatar = base
	_font_head = _font_with_spacing(base, 1)   # 40px ≈ 2.5%
	_font_display = _font_with_spacing(base, 2) # 64px ≈ 3.1%


func _font_with_spacing(base: Font, spacing_px: int) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = base
	fv.spacing_glyph = spacing_px
	return fv


func _load_ui() -> Dictionary:
	if not FileAccess.file_exists(UI_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(UI_PATH))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _text(key: String, fallback: String = "") -> String:
	return str((_ui.get("labels", {}) as Dictionary).get(key, fallback))


func _shot() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(ProjectSettings.globalize_path(_shot_path))
	print("CHRONICLE_SHOT err=", err, " path=", _shot_path)
	get_tree().quit()


# ============================================================
# 版式 v2：题头（标题+CTA）→ 64 档大字 → 上带双栏（账目｜名册）→ 下带双栏（坑｜复述）
# 禁圆角容器；分隔只用 1px 线；64 档大字全屏唯一
# ============================================================

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var workers: Array = _report.get("workers", [])
	var alive := 0
	var gone := 0
	var fed_total := 0
	for w_row in workers:
		var worker: Dictionary = w_row
		if bool(worker.get("extinct", false)):
			gone += 1
		else:
			alive += 1
	for f_row in _report.get("fed", []):
		fed_total += int((f_row as Dictionary).get("times", 0))

	# —— 题头 ——
	_label(self, _text("note"), Vector2(40, Y_HEAD), 16, SUB)
	_label(self, _title_text(), Vector2(40, Y_TITLE), 40, TEXT, -1.0, -1.0, _font_head)
	var cta := _button(Rect2(900, 52, 340, 36), _text("footer"))
	cta.pressed.connect(_on_continue_pressed)
	_label(self, _text("footer_note"), Vector2(900, 96), 16, SUB, 340)

	# —— 全屏唯一 64 档大字 ——
	_label(self, "%d 投喂 · %d/%d 在岗 · %d 断代" % [fed_total, alive, workers.size(), gone],
		Vector2(40, Y_STAT), 64, TEXT, -1.0, -1.0, _font_display)
	_rect(self, Rect2(40, Y_RULE_TOP, 1200, 1), LINE)

	# —— 上带双栏 ——
	_col_feeds(40, 544)
	_rect(self, Rect2(624, Y_COL_HEAD, 1, Y_RULE_MID - Y_COL_HEAD), LINE)
	_col_duty(656, 584)
	_rect(self, Rect2(40, Y_RULE_MID, 1200, 1), LINE)

	# —— 下带双栏 ——
	_col_pitfalls(40, 544)
	_col_recap(656, 584)

	# 质感层：纸纹 + 暗角（审计 ⑬）
	_grain()
	_vignette()


func _title_text() -> String:
	var chapter := GameState.chapter_title
	if chapter == "":
		return _text("title_fallback", "城志")
	return _text("title_format", "%s") % chapter


## 左上：这一章你喂了什么（账本行：左名右值，4px 条，底部分隔线）
func _col_feeds(x: float, w: float) -> void:
	_label(self, _text("col_feeds_title"), Vector2(x, Y_COL_HEAD), 22, TEXT)
	_label(self, _text("col_feeds_note"), Vector2(x, Y_COL_NOTE), 16, SUB)
	var y := Y_ROWS
	var feeds: Array = _report.get("fed", [])
	if feeds.is_empty():
		_label(self, _text("empty_feeds"), Vector2(x, y), 22, SUB)
		return
	var max_count := 1
	for f in feeds:
		max_count = maxi(max_count, int((f as Dictionary).get("times", 0)))
	for f in feeds.slice(0, 4):
		var row: Dictionary = f
		var count := int(row.get("times", 0))
		_label(self, str(row.get("name", row.get("id", ""))), Vector2(x, y), 22, TEXT)
		_label(self, "×%d" % count, Vector2(x + w - 72, y + 2), 22, TEXT, 72)
		var bw := 48.0 + 200.0 * float(count) / float(maxi(1, max_count))
		_rect(self, Rect2(x, y + 32, bw, 4), BAD if bool(row.get("danger", false)) else GOOD)
		_rect(self, Rect2(x, y + 42, w, 1), LINE)
		y += 48


## 右上：谁上工了 · 谁断代了（名册行 + 朱印断代章 + 墓志行）
func _col_duty(x: float, w: float) -> void:
	var workers: Array = _report.get("workers", [])
	var alive_rows: Array = []
	var extinct_rows: Array = []
	for w_row in workers:
		var worker: Dictionary = w_row
		if bool(worker.get("extinct", false)):
			extinct_rows.append(worker)
		else:
			alive_rows.append(worker)
	_label(self, _text("col_duty_title"), Vector2(x, Y_COL_HEAD), 22, TEXT)
	_label(self, _text("col_duty_note", "在岗 %d · 断代 %d · 加成只算在岗") % [alive_rows.size(), extinct_rows.size()],
		Vector2(x, Y_COL_NOTE), 16, SUB)
	var y := Y_ROWS
	var duty_map: Dictionary = _ui.get("species_duty", {})
	var rim_map: Dictionary = _ui.get("species_rim", {})
	for row in alive_rows.slice(0, 3):
		var worker: Dictionary = row
		var sid := str(worker.get("id", ""))
		_avatar(Vector2(x, y + 2), Color(str(rim_map.get(sid, "#8FA3B8"))), false, str(worker.get("name", sid)).left(1))
		_label(self, str(worker.get("name", sid)), Vector2(x + 56, y + 8), 22, TEXT)
		var fed := int(worker.get("fed", 0))
		var delta := "→ ±0" if fed == 0 else "↑ +%d" % fed
		_label(self, "%s %d 次   %s" % [str(duty_map.get(sid, "上工")), fed, delta],
			Vector2(x + w - 280, y + 12), 16, SUB if fed == 0 else GOOD, 280)
		_rect(self, Rect2(x, y + 46, w, 1), LINE)
		y += 44
	# 断代块：红只上三处（名字 / 头像框 / 朱印），副注保持次要灰
	if extinct_rows.is_empty():
		_label(self, _text("all_alive"), Vector2(x, y + 12), 16, SUB)
		return
	var gone_row: Dictionary = extinct_rows[0]
	var gid := str(gone_row.get("id", ""))
	_avatar(Vector2(x, y + 2), BAD, true, str(gone_row.get("name", gid)).left(1))
	_label(self, str(gone_row.get("name", gid)), Vector2(x + 56, y + 8), 22, BAD)
	_stamp(Vector2(x + 148, y - 2))
	_label(self, _text("extinct_duty", "它本可以干的活：%s") % str(duty_map.get(gid, "")),
		Vector2(x + 56, y + 40), 16, SUB, -1.0, w - 64)
	_label(self, _text("extinct_note"), Vector2(x + 56, y + 64), 16, SUB, -1.0, w - 64)


## 左下：你踩的坑（单行账本行，行距 38）
func _col_pitfalls(x: float, w: float) -> void:
	_label(self, _text("col_pitfalls_title"), Vector2(x, Y_BAND_HEAD), 16, SUB)
	var y := Y_BAND_ROWS
	var copy_map: Dictionary = _ui.get("mistake_copy", {})
	var rows: Array = []
	var mistakes: Dictionary = _report.get("mistakes", {})
	for kind in mistakes.keys():
		var copy: Dictionary = copy_map.get(str(kind), {})
		rows.append({
			"title": str(copy.get("title", kind)),
			"note": str(copy.get("note", "")),
			"count": int(mistakes[kind]),
		})
	rows.sort_custom(func(a, b): return int(a["count"]) > int(b["count"]))
	if rows.is_empty():
		_label(self, _text("empty_pitfalls"), Vector2(x, y), 22, SUB)
		return
	for row in rows.slice(0, 2):
		_label(self, str(row["title"]), Vector2(x, y), 22, TEXT)
		_label(self, str(row["note"]), Vector2(x + 264, y + 6), 16, SUB, 232)
		_label(self, "×%d" % int(row["count"]), Vector2(x + w - 72, y + 2), 22, SUB, 72)
		y += 38
	if rows.size() > 2:
		_label(self, "…另有 %d 类失误" % (rows.size() - 2), Vector2(x, y + 2), 16, SUB)


## 右下：复述题（编号单行）
func _col_recap(x: float, w: float) -> void:
	_label(self, _text("recap_title"), Vector2(x, Y_BAND_HEAD), 16, SUB)
	var y := Y_BAND_ROWS
	var answered: Dictionary = GameState.flags.get("recap_answered", {})
	var questions: Array = _ui.get("recap", [])
	for i in questions.size():
		var done := bool(answered.get(str(i), false))
		_label(self, "%02d" % (i + 1), Vector2(x, y + 6), 16, SUB)
		_label(self, str(questions[i]), Vector2(x + 44, y), 22, TEXT)
		_label(self, _text("recap_done") if done else _text("recap_pending"),
			Vector2(x + w - 76, y + 4), 16, GOOD if done else SUB, 76)
		y += 38


# ============================================================
# 文牍零件（全部无圆角或圆角 0）
# ============================================================

## 标本框头像：2px 识别色 rim + 篆刻内框/角饰 + 姓氏单字（宋体）；断代灰化 + 裂纹——绝不留空框
func _avatar(pos: Vector2, rim: Color, extinct: bool, glyph: String) -> void:
	var p := Panel.new()
	p.position = pos
	p.size = Vector2(40, 40)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = DEAD_BODY if extinct else BODY
	sb.border_color = BAD if extinct else rim
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(0)
	p.add_theme_stylebox_override("panel", sb)
	add_child(p)
	var line_color := Color(SUB.r, SUB.g, SUB.b, 0.34) if extinct else Color(rim.r, rim.g, rim.b, 0.34)
	# 篆刻内框：inset 5 的 1px 细框
	var inner := Panel.new()
	inner.position = Vector2(5, 5)
	inner.size = Vector2(30, 30)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var isb := StyleBoxFlat.new()
	isb.bg_color = Color(0, 0, 0, 0)
	isb.draw_center = false
	isb.border_color = line_color
	isb.set_border_width_all(1)
	isb.set_corner_radius_all(0)
	inner.add_theme_stylebox_override("panel", isb)
	p.add_child(inner)
	# 角饰：左上 / 右下短刻线
	_rect(p, Rect2(7, 6, 6, 1), line_color)
	_rect(p, Rect2(6, 7, 1, 6), line_color)
	_rect(p, Rect2(27, 33, 6, 1), line_color)
	_rect(p, Rect2(33, 27, 1, 6), line_color)
	# 姓氏单字（篆刻感：宋体 Bold 居中）
	var l := Label.new()
	l.text = glyph
	l.size = Vector2(40, 40)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 20)
	if _font_avatar != null:
		l.add_theme_font_override("font", _font_avatar)
	l.add_theme_color_override("font_color", SUB if extinct else rim)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	# 断代裂纹：两道灰细线
	if extinct:
		var c1 := ColorRect.new()
		c1.color = Color(SUB.r, SUB.g, SUB.b, 0.5)
		c1.position = Vector2(1, 15)
		c1.size = Vector2(26, 1)
		c1.rotation_degrees = 16.0
		c1.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(c1)
		var c2 := ColorRect.new()
		c2.color = Color(SUB.r, SUB.g, SUB.b, 0.5)
		c2.position = Vector2(13, 7)
		c2.size = Vector2(22, 1)
		c2.rotation_degrees = -24.0
		c2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		p.add_child(c2)


## 朱印「断」：方形红章，微旋 1.5°，圆角 0（不占 ⑨ 名额）
func _stamp(pos: Vector2) -> void:
	var p := Panel.new()
	p.position = pos
	p.size = Vector2(52, 52)
	p.rotation_degrees = 1.5
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.pivot_offset = Vector2(26, 26)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(BAD.r, BAD.g, BAD.b, 0.10)
	sb.border_color = BAD
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(0)
	p.add_theme_stylebox_override("panel", sb)
	var l := Label.new()
	l.text = "断"
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_color", BAD)
	l.size = Vector2(52, 52)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(l)
	add_child(p)


## CTA：文牍式文字钮——透明底 + 底部 1px 线，hover/focus 换有益绿，圆角 0，右对齐
func _button(r: Rect2, text: String) -> Button:
	var b := Button.new()
	b.position = r.position
	b.size = r.size
	b.text = text
	b.custom_minimum_size = r.size
	b.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", GOOD)
	b.add_theme_color_override("font_focus_color", GOOD)
	b.add_theme_color_override("font_pressed_color", GOOD)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0, 0, 0, 0)
	normal.border_width_bottom = 1
	normal.border_color = LINE
	normal.set_corner_radius_all(0)
	b.add_theme_stylebox_override("normal", normal)
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0, 0, 0, 0)
	hover.border_width_bottom = 2
	hover.border_color = GOOD
	hover.set_corner_radius_all(0)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0, 0, 0, 0)
	focus.border_width_bottom = 2
	focus.border_color = GOOD
	focus.set_corner_radius_all(0)
	b.add_theme_stylebox_override("focus", focus)
	add_child(b)
	# 文字 CTA 走第二档皮肤：五态齐（含 focus 那圈 2px 描边），但不在石碑墙上贴木牌
	BtnSkin.apply_text(b, GOOD, 22)
	return b


# ============================================================
# 质感层（审计 ⑬）：纸纹 Grain + 暗角 Vignette，永远在最上层
# ============================================================

func _grain() -> void:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	noise.frequency = 0.9
	noise.seed = 7
	var nt := NoiseTexture2D.new()
	nt.noise = noise
	nt.width = 256
	nt.height = 256
	nt.seamless = true
	var tr := TextureRect.new()
	tr.name = "Grain"
	tr.texture = nt
	tr.stretch_mode = TextureRect.STRETCH_TILE
	tr.modulate = Color(1, 1, 1, 0.06)
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)


func _vignette() -> void:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.34)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(0.5, 0.0)
	gt.width = 256
	gt.height = 144
	var tr := TextureRect.new()
	tr.name = "Vignette"
	tr.texture = gt
	tr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)


# ============================================================
# 基础件
# ============================================================

func _on_continue_pressed() -> void:
	SceneRouter.goto_story()


func _label(parent: Control, text: String, pos: Vector2, size_px: int, color: Color, right_w := -1.0, wrap_w := -1.0, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", size_px)
	if font != null:
		l.add_theme_font_override("font", font)
	l.add_theme_color_override("font_color", color)
	if right_w > 0:
		l.size = Vector2(right_w, size_px + 10)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	elif wrap_w > 0:
		l.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		l.size = Vector2(wrap_w, size_px * 3)
	parent.add_child(l)
	return l


func _rect(parent: Control, r: Rect2, color: Color) -> ColorRect:
	var cr := ColorRect.new()
	cr.color = color
	cr.position = r.position
	cr.size = r.size
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(cr)
	return cr
