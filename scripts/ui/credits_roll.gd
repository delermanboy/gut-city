extends CanvasLayer
## 游戏内鸣谢（退出时播放）。
##
##
##
## 二维码硬规矩（音效师/视频师两边都踩过的坑）：
##   `logo_yantu_qrcode.png` 是 1280²、四周约 90px 白边、中心嵌徽章的原件。
##   **不许滤镜、不许半透明、不许裁白边、不许重压缩**——否则扫不出来。
##   所以这里不 modulate、不加描边、不放大到非整数倍；显示尺寸取 300 设计 px。
##
## 播放期间吃掉所有输入（ESC / 回车 / 点击都不许跳过），播完才发 finished，调用方拿到才 quit。

signal finished
## 只在「设置 → 制作名录」那种覆盖层用法里发：退出播放不发它，走 finished
signal closed

const CREDITS_PATH := "res://data/credits.json"
## 授权与来源：CC BY 4.0 要求署名，这屏也要带，不能只留在旧名录里
const LICENCE_PATH := "res://data/credits.txt"
const FPS := 30.0
## 连续滚动的时长：内容总高约 3460 设计 px，视口 1080，扣掉头尾停留后约 91 px/s。
## 比旧的 24s 长：八幕换幕能压到 24s，连续滚动压不到——压快了读不完。
## 设计 px，按原速比例 38 × 3910/3460 ≈ 43，时长从 38 提到 43，不靠加速硬塞。
const GAME_DURATION := 43.0
const TOTAL_FRAMES := 1290          # = GAME_DURATION * FPS

const LOGO_TEX := "res://assets/branding/logo_yantu_clean_1024.png"
const QR_TEX := "res://assets/branding/logo_yantu_qrcode.png"

## 原件多为白底，已统一成「白底透明 + 纯白圆角卡片」，否则白方块压在黑底上很脏。
const LOGO_WALL := [
	"res://assets/branding/logos/logo_01.png",   # 南京医科大学
	"res://assets/branding/logos/logo_02.png",   # 南京医科大学第二附属医院
	"res://assets/branding/logos/logo_03.png",   # 炎途有光
	"res://assets/branding/logos/logo_04.png",   # HUAWEI
	"res://assets/branding/logos/logo_05.png",   # NVIDIA
	"res://assets/branding/logos/logo_06.png",   # deepseek
	"res://assets/branding/logos/logo_07.png",   # Lenovo
	"res://assets/branding/logos/logo_08.png",   # Microsoft
	"res://assets/branding/logos/logo_09.png",   # 智谱 · AI
]
const LOGO_CARD := 140.0
const LOGO_GAP := 20.0
const LOGO_PER_ROW := 5

const FONT_SERIF := preload("res://assets/fonts/NotoSerifSC-Bold.otf")
const FONT_SANS := preload("res://assets/fonts/NotoSansSC-Regular.otf")
const INK := Color("#EFE6D2")
const INK_HEAD := Color("#8FA3B8")
const BG := Color(0.039, 0.039, 0.047, 1.0)   # #0A0A0C

## 设计坐标 1920×1080 → 逻辑 1280×720
const S := 2.0 / 3.0
const VIEW_W := 1920.0
const VIEW_H := 1080.0

## 文字列左右边界：避开左侧徽章（右缘 384）与右侧二维码（左缘 1548），中线仍在 960
const COL_LEFT := 500.0
const COL_RIGHT := 1420.0

## 两侧品牌件（设计 px）
const LOGO_SIZE := 300.0
const LOGO_POS := Vector2(84.0, 400.0)
const QR_SIZE := 300.0
const QR_POS := Vector2(1548.0, 400.0)
const CAPTION := "扫码关注 · 炎途有光"

## 头尾停留：开场块与片尾卡各停一会儿再走 / 走完再收，避免「刚看清就走了」
const HEAD_HOLD := 2.6
const TAIL_HOLD := 2.8
## 加速不是跳过：只把 delta 乘上去，位置连续、不跳段，松手立刻回原速。
const BOOST_MUL := 4.0

var duration := GAME_DURATION
## 是否正被「加速键」按住
var _boost := false
## true  = 退出时播：吃掉所有输入，播完发 finished，QuitGate 收到才真退出
## false = 覆盖层看（设置 → 制作名录）：带「返回」按钮，Esc 关，走到末尾停住等人关
var exit_mode := true

var _t := 0.0
var _done := false
var _data: Dictionary = {}
var _col: Control = null
var _content_h := 0.0
var _open_h := 0.0
var _end_h := 0.0
var _start_off := 0.0
var _end_off := 0.0
var _off := 0.0
var _blocks: Array = []
var _y := 0.0


func _ready() -> void:
	layer = 128
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_backdrop()
	_data = _load()
	if _data.is_empty():
		var warn := _label("鸣谢名单缺失：%s" % CREDITS_PATH, 22.0, INK, FONT_SANS, HORIZONTAL_ALIGNMENT_CENTER)
		warn.position = Vector2(0, _d(500))
		warn.size = Vector2(_d(VIEW_W), _d(40))
		add_child(warn)
	else:
		_build_column()
		_build_brand()
		_build_edges()
		_compute_travel()
		if not exit_mode:
			_build_close()
	set_process(true)


# ---------------------------------------------------------------- 底

func _build_backdrop() -> void:
	var base := ColorRect.new()
	base.name = "Bg"
	base.color = BG
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	base.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(base)
	# 四角轻压：纯平黑会让中间的滚动字「浮」起来，压一层极淡的径向暗角稳住画面。
	# 用逐像素小图而不是 GradientTexture2D：GL Compatibility 下后者取不到图像（整块画白）。
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var u := (float(x) / 63.0) * 2.0 - 1.0
			var v := (float(y) / 63.0) * 2.0 - 1.0
			var d := sqrt(u * u + v * v) * 0.7071
			img.set_pixel(x, y, Color(0, 0, 0, clampf(pow(d, 2.4) * 0.55, 0.0, 0.55)))
	var vig := TextureRect.new()
	vig.name = "Vignette"
	vig.texture = ImageTexture.create_from_image(img)
	vig.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vig.stretch_mode = TextureRect.STRETCH_SCALE
	vig.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(vig)


# ---------------------------------------------------------------- 滚动列

func _build_column() -> void:
	_col = Control.new()
	_col.name = "RollColumn"
	_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_col.position = Vector2.ZERO
	add_child(_col)
	_y = 0.0

	var o: Dictionary = _data.get("opening", {})
	var open_y := _y
	_add_line(str(o.get("small", "STAFF")), 18.0, INK_HEAD, FONT_SANS, HORIZONTAL_ALIGNMENT_CENTER, 26.0)
	_gap(20.0)
	_add_line(str(o.get("title", _data.get("title", ""))), 84.0, INK, FONT_SERIF, HORIZONTAL_ALIGNMENT_CENTER, 120.0)
	_gap(8.0)
	_add_line(str(o.get("subtitle", "制 作 人 员")), 30.0, INK, FONT_SANS, HORIZONTAL_ALIGNMENT_CENTER, 46.0)
	_gap(96.0)
	_add_line(str(o.get("game_by", "A GAME BY")), 18.0, INK_HEAD, FONT_SANS, HORIZONTAL_ALIGNMENT_CENTER, 26.0)
	_gap(10.0)
	_add_line(str(o.get("studio", _data.get("studio", ""))), 34.0, INK, FONT_SANS, HORIZONTAL_ALIGNMENT_CENTER, 50.0)
	_gap(170.0)
	_open_h = _y - open_y
	_blocks.append({"y": open_y, "h": _open_h})

	for sec in _data.get("sections", []):
		var by := _y
		_add_line(str(sec.get("header", "")), 30.0, INK_HEAD, FONT_SERIF, HORIZONTAL_ALIGNMENT_CENTER, 46.0)
		_gap(30.0)
		for item in sec.get("items", []):
			_add_row(str(item.get("role", "")), str(item.get("name", "")), 70.0)
		_gap(120.0)
		_blocks.append({"y": by, "h": _y - by})

	# 支持单位 logo 墙：放在「支持与致谢」段落之后、寄语之前。
	var wall_y := _y
	_gap(40.0)
	_add_line("支 持 单 位", 26.0, INK_HEAD, FONT_SANS, HORIZONTAL_ALIGNMENT_CENTER, 40.0)
	_gap(28.0)
	_add_logo_wall()
	_gap(96.0)
	_blocks.append({"y": wall_y, "h": _y - wall_y})

	var closing_y := _y
	_gap(20.0)
	for line in _data.get("closing", []):
		_add_line(str(line), 40.0, INK, FONT_SERIF, HORIZONTAL_ALIGNMENT_CENTER, 62.0)
		_gap(20.0)
	_gap(130.0)
	_blocks.append({"y": closing_y, "h": _y - closing_y})

	# 授权与来源：放在寄语之后、片尾卡之前。CC BY 4.0 要求署名，
	# 这屏是退出时给玩家看的最后一屏，授权不能只藏在设置里那份旧名录里。
	var lic_y := _y
	for line in _licence_lines():
		_add_line(line, 20.0, INK_HEAD, FONT_SANS, HORIZONTAL_ALIGNMENT_CENTER, 36.0)
	_gap(120.0)
	if _y > lic_y:
		_blocks.append({"y": lic_y, "h": _y - lic_y})

	var end_y := _y
	var card: Dictionary = _data.get("end_card", {})
	_add_line(str(card.get("title", "")), 48.0, INK, FONT_SERIF, HORIZONTAL_ALIGNMENT_CENTER, 72.0)
	_gap(16.0)
	_add_line(str(card.get("line", "感谢游玩")), 34.0, INK, FONT_SANS, HORIZONTAL_ALIGNMENT_CENTER, 50.0)
	_gap(16.0)
	_add_line(str(card.get("copyright", "")), 22.0, INK_HEAD, FONT_SANS, HORIZONTAL_ALIGNMENT_CENTER, 34.0)
	_gap(220.0)
	_end_h = _y - end_y
	_blocks.append({"y": end_y, "h": _end_h})

	_content_h = _y
	_col.size = Vector2(_d(VIEW_W), _d(_content_h))


## 一行字：整列宽、竖向居中。
func _add_line(text: String, size_px: float, color: Color, font: Font, align: int, h: float) -> void:
	if text.strip_edges() == "":
		return
	var l := _label(text, size_px, color, font, align)
	l.position = Vector2(_d(COL_LEFT), _d(_y))
	l.size = Vector2(_d(COL_RIGHT - COL_LEFT), _d(h))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_col.add_child(l)
	_y += h


## 一条名录：职务靠左、名字靠右，右侧对齐成同一条竖线（对照图就是这个排法）。
## 名字栏给 720 设计 px，超宽自动降字号（长单位名如「杭州深度求索…梁文峰先生」不折行、不越界）。
func _add_row(role: String, name: String, h: float) -> void:
	var role_w := 200.0
	var name_w := (COL_RIGHT - COL_LEFT) - role_w
	var r := _label(role, 34.0, INK, FONT_SANS, HORIZONTAL_ALIGNMENT_LEFT)
	r.position = Vector2(_d(COL_LEFT), _d(_y))
	r.size = Vector2(_d(role_w), _d(h))
	r.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_col.add_child(r)

	var fit := _fit_px(name, FONT_SANS, 34.0, name_w - 24.0, 22.0)
	var n := _label(name, fit, INK, FONT_SANS, HORIZONTAL_ALIGNMENT_RIGHT)
	n.position = Vector2(_d(COL_LEFT + role_w), _d(_y))
	n.size = Vector2(_d(name_w), _d(h))
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_col.add_child(n)
	_y += h


func _gap(v: float) -> void:
	_y += v


## 支持单位墙：每行 5 个、最后一行居中，卡片白底圆角、logo 等比缩进。
## 缺图只告警不崩——名单少一个单位比整屏打不开强。
func _add_logo_wall() -> void:
	var n: int = LOGO_WALL.size()
	var rows: int = int(ceil(float(n) / float(LOGO_PER_ROW)))
	var row_h: float = LOGO_CARD + LOGO_GAP
	for i in n:
		var r: int = i / LOGO_PER_ROW
		var c: int = i % LOGO_PER_ROW
		var in_row: int = mini(LOGO_PER_ROW, n - r * LOGO_PER_ROW)
		var row_w: float = float(in_row) * LOGO_CARD + float(maxi(in_row - 1, 0)) * LOGO_GAP
		var x: float = (VIEW_W - row_w) * 0.5 + float(c) * (LOGO_CARD + LOGO_GAP)
		var y: float = _y + float(r) * row_h
		var path: String = LOGO_WALL[i]
		if not ResourceLoader.exists(path):
			push_warning("[CreditsRoll] 缺支持单位 logo %s" % path)
			continue
		var tr := TextureRect.new()
		tr.name = "SupLogo%02d" % (i + 1)
		tr.texture = load(path)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tr.position = Vector2(_d(x), _d(y))
		tr.size = Vector2(_d(LOGO_CARD), _d(LOGO_CARD))
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_col.add_child(tr)
	_y += float(rows) * LOGO_CARD + float(maxi(rows - 1, 0)) * LOGO_GAP


# ---------------------------------------------------------------- 两侧品牌件

func _build_brand() -> void:
	if ResourceLoader.exists(LOGO_TEX):
		var logo := TextureRect.new()
		logo.name = "Logo"
		logo.texture = load(LOGO_TEX)
		logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		logo.position = Vector2(_d(LOGO_POS.x), _d(LOGO_POS.y))
		logo.size = Vector2(_d(LOGO_SIZE), _d(LOGO_SIZE))
		logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(logo)
	else:
		push_warning("[CreditsRoll] 缺公众号徽章 %s" % LOGO_TEX)

	if ResourceLoader.exists(QR_TEX):
		var qr := TextureRect.new()
		qr.name = "Qr"
		qr.texture = load(QR_TEX)
		qr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		qr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		qr.position = Vector2(_d(QR_POS.x), _d(QR_POS.y))
		qr.size = Vector2(_d(QR_SIZE), _d(QR_SIZE))
		qr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		# 不设 modulate：二维码一旦半透明就扫不出来（视频那条 CTA 上踩过）
		add_child(qr)
		var cap := _label(CAPTION, 18.0, INK_HEAD, FONT_SANS, HORIZONTAL_ALIGNMENT_CENTER)
		cap.name = "QrCaption"
		cap.position = Vector2(_d(QR_POS.x), _d(QR_POS.y + QR_SIZE + 14.0))
		cap.size = Vector2(_d(QR_SIZE), _d(28))
		add_child(cap)
	else:
		push_warning("[CreditsRoll] 缺公众号二维码 %s" % QR_TEX)


## 上下各压一条底色渐变，滚动字进出画面时不会「硬冒出来」。
## 底色是纯色，所以渐变条与背景同色，只在有字的地方显形。
func _build_edges() -> void:
	var h := 110.0
	for at_top in [true, false]:
		var img := Image.create(1, 64, false, Image.FORMAT_RGBA8)
		for y in 64:
			var t := float(y) / 63.0
			var a := (1.0 - t) if at_top else t
			img.set_pixel(0, y, Color(BG.r, BG.g, BG.b, a))
		var tr := TextureRect.new()
		tr.texture = ImageTexture.create_from_image(img)
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.position = Vector2(0, 0.0 if at_top else _d(VIEW_H - h))
		tr.size = Vector2(_d(VIEW_W), _d(h))
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tr)


## 覆盖层用法的「返回」按钮：底部居中，细长条，压在渐隐带上不挡字。
## 不用 BtnSkin：木牌九宫格的最小尺寸比这里要的条子大，套上去会把按钮顶成一块板。
func _build_close() -> void:
	var btn := Button.new()
	btn.name = "CloseBtn"
	btn.text = "返回（Esc）"
	btn.position = Vector2(_d(VIEW_W * 0.5 - 100.0), _d(VIEW_H - 92.0))
	btn.size = Vector2(_d(200.0), _d(52.0))
	btn.custom_minimum_size = Vector2(_d(200.0), _d(52.0))
	btn.add_theme_font_override("font", FONT_SANS)
	btn.add_theme_font_size_override("font_size", int(round(20.0 * S)))
	btn.add_theme_color_override("font_color", INK)
	btn.add_theme_color_override("font_hover_color", Color("#FFFFFF"))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.10, 0.11, 0.13, 0.92)
	box.border_color = Color(0.42, 0.46, 0.52, 0.85)
	box.set_border_width_all(1)
	box.set_corner_radius_all(int(round(26.0 * S)))
	box.content_margin_left = _d(24.0)
	box.content_margin_right = _d(24.0)
	btn.add_theme_stylebox_override("normal", box)
	var hover := box.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.16, 0.18, 0.21, 0.96)
	btn.add_theme_stylebox_override("hover", hover)
	var press := box.duplicate() as StyleBoxFlat
	press.bg_color = Color(0.07, 0.08, 0.09, 0.98)
	btn.add_theme_stylebox_override("pressed", press)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.pressed.connect(close)
	add_child(btn)


## 授权与来源：直接读 data/credits.txt（与 docs/audio 粘贴块逐字节一致的那一份）。
## 段头的破折号在这屏上是噪音，剥掉；空行丢掉。
func _licence_lines() -> Array:
	var out: Array = []
	if not FileAccess.file_exists(LICENCE_PATH):
		return out
	var txt := FileAccess.get_file_as_string(LICENCE_PATH)
	for raw in txt.split("\n"):
		var line := String(raw).strip_edges()
		if line == "":
			continue
		if line.begins_with("——"):
			line = line.trim_prefix("——").trim_suffix("——").strip_edges()
		if line == "":
			continue
		out.append(line)
	return out


# ---------------------------------------------------------------- 行进

## 起点：开场块居中；终点：片尾卡居中。两头各留一段静止，中间线性匀速。
func _compute_travel() -> void:
	_start_off = (VIEW_H - _open_h) * 0.5
	_end_off = -( _content_h - _end_h ) + (VIEW_H - _end_h) * 0.5
	_off = _start_off
	_col.position.y = _d(_off)


func _process(delta: float) -> void:
	if _done:
		return
	_t += delta * (BOOST_MUL if _boost else 1.0)
	var dur := maxf(duration, 0.05)
	if _t >= dur:
		if exit_mode:
			_finish()
		else:
			# 覆盖层看：走完停在片尾卡，不退出、不重播，等人按返回
			set_process(false)
			_off = _end_off
			if _col != null:
				_col.position.y = _d(_off)
		return
	var k := _scroll_k(_t, dur)
	_off = lerpf(_start_off, _end_off, k)
	_col.position.y = _d(_off)


func _scroll_k(t: float, dur: float) -> float:
	if HEAD_HOLD + TAIL_HOLD >= dur:
		return clampf(t / dur, 0.0, 1.0)
	if t <= HEAD_HOLD:
		return 0.0
	if t >= dur - TAIL_HOLD:
		return 1.0
	return (t - HEAD_HOLD) / (dur - HEAD_HOLD - TAIL_HOLD)


## 视口中线正落在哪一块（探针/自测用；八幕时代是「第几幕」，现在是「第几块」）
func current_act() -> int:
	if _blocks.is_empty():
		return 0
	var cy := VIEW_H * 0.5 - _off
	for i in _blocks.size():
		var b: Dictionary = _blocks[i]
		if cy < float(b["y"]) + float(b["h"]):
			return i
	return _blocks.size() - 1


# ---------------------------------------------------------------- 工具

func _label(text: String, design_px: float, color: Color, font: Font, align: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", int(round(design_px * S)))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 超宽自动降字号：给定最大宽度，从 size_px 往下找第一个排得下的字号，不低于 min_px。
func _fit_px(text: String, font: Font, size_px: float, max_design_w: float, min_px: float) -> float:
	var s := size_px
	while s > min_px:
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, int(round(s * S))).x / S
		if w <= max_design_w:
			return s
		s -= 1.0
	return min_px


func _d(v: float) -> float:
	return v * S


func _load() -> Dictionary:
	if not FileAccess.file_exists(CREDITS_PATH):
		push_warning("[CreditsRoll] 缺 %s" % CREDITS_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CREDITS_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("[CreditsRoll] %s 解析失败" % CREDITS_PATH)
		return {}
	return parsed


## 播放结束（唯一出口）：重复调用只算一次
func _finish() -> void:
	if _done:
		return
	_done = true
	set_process(false)
	visible = false
	finished.emit()


## 测试用：立刻走到结尾（不绕过 finished 语义）
## **只在调试构建里可用**：正式构建里任何代码路径调它，都会让「必须放完才能关」形同虚设，
## 所以这里直接拒绝执行。它也不绑定任何按钮/按键，只给自测用。
func finish_now() -> void:
	if not OS.is_debug_build():
		push_warning("[CreditsRoll] finish_now() 在正式构建里被拒绝执行")
		return
	_t = maxf(duration, 0.05)
	_finish()


func is_done() -> bool:
	return _done


## 播放期间：左键 / 空格**长按**加速滚动（乘 4），松手回原速。
## 退出播放（exit_mode）：除加速键外所有输入都吃掉——ESC / 回车 / 点击都不许跳过整段。
## 覆盖层用法（设置 → 制作名录）：要能点「返回」、要能按 Esc 关，所以不吞输入。
func _input(event: InputEvent) -> void:
	if _done:
		return
	if event is InputEventKey and (event as InputEventKey).keycode == KEY_SPACE:
		_boost = (event as InputEventKey).pressed
	elif event is InputEventMouseButton \
			and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		_boost = (event as InputEventMouseButton).pressed
	if exit_mode:
		if event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton:
			get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		close()


## 覆盖层关闭：发 closed，不退出游戏
func close() -> void:
	if _done:
		return
	_done = true
	set_process(false)
	visible = false
	closed.emit()


## 覆盖层重新打开时从头放：关过一次之后 _done=true，不重置就「再打开是一张静止图」
func restart() -> void:
	_done = false
	_t = 0.0
	_off = _start_off
	if _col != null:
		_col.position.y = _d(_off)
	visible = true
	set_process(true)
