extends RefCounted
## 字排模板（宣传片 + 章节卡同族）
##
## 三级字号 / 12 栏网格 / 80px 安全区 / 字幕出场动画，全部按 1280×720 设计空间给数。
## 字体：标题 NotoSerifSC-Bold（与章节卡同一支），正文 NotoSansSC-Regular。
##
## 用法（字幕出场）：
##   var fv := TypeScale.make_title_font()
##   var lab := TypeScale.make_label("油 雨", 108, fv, TypeScale.COL_PAPER, 6)
##   TypeScale.animate_subtitle(lab, 0.4, 0.0)     # 内部用 _process 驱动的简化版见 SubtitleIn
##
## 网格换算：col_x(i) 给第 i 栏左边界；span(i, n) 给跨 n 栏的宽度。

const W := 1280.0
const H := 720.0

const FONT_TITLE := "res://assets/fonts/NotoSerifSC-Bold.otf"
const FONT_BODY := "res://assets/fonts/NotoSansSC-Regular.otf"

# ---- 三级字号（1280×720 设计空间；1080p 输出时整体 ×1.5）----
const SIZE_TITLE_MIN := 96
const SIZE_TITLE_MAX := 120
const SIZE_KICKER := 28       # 副标 / 小标题
const SIZE_NOTE := 20         # 说明 / 落款 / 角标

# ---- 网格 ----
const MARGIN := 80.0          # 安全区：四边各 80px
const COLUMNS := 12
const GUTTER := 20.0
const CONTENT_W := W - MARGIN * 2.0                              # 1120
const COL_W := (CONTENT_W - GUTTER * float(COLUMNS - 1)) / float(COLUMNS)   # 75.0

# ---- 色（和章节卡同一套）----
const COL_PAPER := Color("#EFE6D2")
const COL_AMBER := Color("#C9862E")
const COL_COLD := Color("#8FA3B8")
const COL_WARM_GREY := Color("#9C9384")
const COL_INK := Color("#0B141F")

# ---- 字幕出场 ----
const SUB_IN_DUR := 0.4        # 字距 40→0 + 透明 0→1，CUBIC OUT
const SUB_TRACK_FROM := 40.0   # 起始字距（px，1280 设计空间）


static func col_x(i: int) -> float:
	return MARGIN + float(i) * (COL_W + GUTTER)


static func span_width(n: int) -> float:
	n = clampi(n, 1, COLUMNS)
	return COL_W * float(n) + GUTTER * float(n - 1)


static func safe_rect() -> Rect2:
	return Rect2(Vector2(MARGIN, MARGIN), Vector2(CONTENT_W, H - MARGIN * 2.0))


## 标题字号：按字数在 96–120 之间取，少字取大、多字取小（保证不出安全区）
static func title_size_for(text: String, span_cols: int = 8) -> int:
	var usable := span_width(span_cols)
	var chars := maxi(text.replace(" ", "").length(), 1)
	var by_width := int(usable / (float(chars) * 1.06))
	return clampi(by_width, SIZE_TITLE_MIN, SIZE_TITLE_MAX)


static func make_font(path: String, tracking: int = 0, embolden: float = 0.0) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = load(path)
	fv.spacing_glyph = tracking
	if embolden > 0.0:
		fv.variation_embolden = embolden
	return fv


static func make_title_font(tracking: int = 8) -> FontVariation:
	return make_font(FONT_TITLE, tracking, 0.38)


static func make_label(text: String, size_px: int, font: Font, color: Color) -> Label:
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_override("font", font)
	lab.add_theme_font_size_override("font_size", size_px)
	lab.add_theme_color_override("font_color", color)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lab


## 字幕出场：把「字距 40→0 + 透明 0→1」按 CUBIC OUT 求值。t 从 0 开始，dur 之后到底。
## 每一帧调一次（或交给 SubtitleIn 节点自动跑）。
static func subtitle_state(t: float, dur: float = SUB_IN_DUR) -> Dictionary:
	var p := clampf(t / maxf(dur, 0.001), 0.0, 1.0)
	var e := 1.0 - pow(1.0 - p, 3.0)
	return {
		"alpha": e,
		"tracking": lerpf(SUB_TRACK_FROM, 0.0, e),
		"rise": lerpf(10.0, 0.0, e),   # 顺带 10px 上浮，纯 alpha 会像「跳出来」
	}


## 一键：给一个 Label 套上出场动画（改的是它自己的 FontVariation，所以每帧重设 spacing_glyph 有效）
static func apply_subtitle_state(lab: Label, base_y: float, t: float, dur: float = SUB_IN_DUR) -> void:
	var st := subtitle_state(t, dur)
	lab.modulate.a = st["alpha"]
	var fv := lab.get_theme_font("font") as FontVariation
	if fv != null:
		fv.spacing_glyph = int(st["tracking"])
	lab.position.y = base_y + st["rise"]
