extends Control
## 菌邻城下图鉴 v2（2026-11-01 返工：右栏压书脊 / 要点截断 / 故事块同句重复 / 标本占位字）
## 版式唯一依据：docs/art/图鉴换皮-实装坐标表-v1.md（1920×1080 设计基准；文件名 v1、内容是 v2 实测版）
## 文案映射与门禁：docs/art/图鉴-文案映射与审计门禁-v1.md
## 纪律：只换皮肤——卡片数据、解锁判定、翻页索引、CodexModel 相关逻辑一个不动。
##
## 坐标系：表上全是 1920×1080 的设计像素，这里统一 ×2/3 落到 1280×720 逻辑视口。
## 截图（1920×1080）与设计像素 1:1，所以 --codex-audit 的读数直接按设计像素打印。

signal closed

const ART_SCALE := 2.0 / 3.0
## 逻辑像素 → 设计像素（读数用）
const DESIGN := 1.5

const FONT_SERIF := preload("res://assets/fonts/NotoSerifSC-Bold.otf")
const FONT_SANS := preload("res://assets/fonts/NotoSansSC-Regular.otf")
const FONT_SANS_BOLD := preload("res://assets/fonts/NotoSansSC-Bold.otf")
const SHADER_PRINT := preload("res://assets/shaders/codex_print.gdshader")

const TEX_PLATE := preload("res://assets/ui/codex/codex_plate_1920.png")
const TEX_SPECIMEN_FRAME := preload("res://assets/ui/codex/specimen_frame.png")
const TEX_SPECIMEN_WARM := preload("res://assets/ui/codex/specimen_warm.png")
const TEX_THUMB_FRAME := preload("res://assets/ui/codex/thumb_frame.png")
const TEX_THUMB_WARM := preload("res://assets/ui/codex/thumb_warm.png")
const TEX_RULE := preload("res://assets/ui/codex/rule_ink.png")
const TEX_PAPER := preload("res://assets/ui/codex/paper_panel.png")
const TEX_STAMP := preload("res://assets/ui/codex/unlock_stamp.png")
const TEX_STAMP_HOVER := preload("res://assets/ui/codex/unlock_stamp_hover.png")
const TEX_STAMP_PRESS := preload("res://assets/ui/codex/unlock_stamp_press.png")

## 卡片 → 标本照片（门禁文档 §2：项目自己的科学点插画，零花费，不用生图）。
## 没配到的卡只留纸面——绝不允许把卡片 id 打成大字当占位。
const CARD_PHOTO := {
	"S1": "pt_roster", "S3": "pt_ledger", "S4": "pt_opportunist",
	"S5": "pt_epithelium_hungry", "S6": "pt_scfa_chain", "S7": "pt_dynamic_steady",
	"S9": "pt_monoculture", "S11": "pt_gut_brain", "S15": "pt_circadian",
}

## 取景（美术 16:2x）：默认 640×640 居中（864 那版下采样 3.25 倍，主体全变芝麻点）
const CARD_CROP := {
	"pt_opportunist": Rect2(120, 112, 640, 640),   # 发光菌落偏左，居中会切掉大半
	"pt_gut_brain": Rect2(448, 60, 640, 640),      # 桥在雾里偏小，往上取让桥占中
}

## 每张图自己的黑/白位（p4 / p96，按取景框实测）：双色调要把亮度铺满「墨→纸」整段，
## 用一组固定 0.10/0.92 会把深图压成黑块（pt_ledger 实测整张只有 49/255）、亮图又冲成白片。
const CARD_TONE := {
	"pt_roster": Vector2(0.046, 0.530),
	"pt_ledger": Vector2(0.070, 0.265),
	"pt_opportunist": Vector2(0.078, 0.639),
	"pt_epithelium_hungry": Vector2(0.076, 0.240),
	"pt_scfa_chain": Vector2(0.088, 0.620),
	"pt_dynamic_steady": Vector2(0.085, 0.302),
	"pt_monoculture": Vector2(0.116, 0.663),
	"pt_gut_brain": Vector2(0.157, 0.637),
	"pt_circadian": Vector2(0.168, 0.861),
}
const TONE_FALLBACK := Vector2(0.06, 0.55)

## 颜色（坐标表 §3 原样）
const INK_HEADER := Color("#584631")
const INK_NAME := Color("#2E2318")
const INK_META := Color("#33271C")
const INK_BLOCK := Color("#231A12")
const INK_STORY := Color("#33271C")
const INK_STAMP := Color("#FAE8D0")

## 安全带（设计像素，坐标表 §1）
const BAND_L_X0 := 285.0
const BAND_L_X1 := 860.0
const BAND_R_X0 := 1058.0
const BAND_R_X1 := 1665.0
const BAND_TOP := 156.0
const BAND_BOTTOM := 945.0
## 书脊暗带：任何东西都不许进这条带（今天的事故就是右栏整列压在它上面）
const SPINE_X0 := 953.0
const SPINE_X1 := 966.0

## 左页（坐标表 §3.1）
const LEFT_HEADER_Y := 156.0
const SPECIMEN_FRAME := Rect2(412, 205, 320, 320)
const SPECIMEN_WINDOW := Rect2(439, 232, 266, 266)
const NAME_Y := 560.0
const NAME_PX := 46.0
const NAME_MIN_PX := 26.0
const EVIDENCE_Y := 632.0
const THUMB_Y := 690.0
## 缩略图（坐标表 §3.1）：三格 160×120、间距 178——**每格必须有一张真图**。
## 现在三格回来，图来自相邻三张卡的标本照片（未解锁的格子里写「未采集」，不留空框）。
const THUMB_SIZE := Vector2(160, 120)
const THUMB_PITCH := 178.0
const THUMB_INSET := 6.0
## 「文献」块：标题 y=700、正文 728 起、行距 34（3 行底边 829，不撞 840 的状态行）
const REFS_TITLE_Y := 700.0
## 文献行：缩略图底边 810 + 8px，18px 字号（1080p 下限）
const REFS_LINE_Y := 818.0
const REFS_Y := 728.0
const REFS_PITCH := 34.0
const COLLECT_Y := 840.0
## 纸签（‹ 上一张 / 下一张 › / ‹ 返回）：三个统一 185×46、同一基线 y=902
const PAGER_Y := 902.0
const TAG_SIZE := Vector2(185, 46)
const TAG_PREV_X := 285.0
const TAG_NEXT_X := 1255.0
## 返回纸签：右缘对齐右页安全带右缘 1665（1665-185）；与「下一张」留 40px 空隙
const BACK_RECT := Rect2(1480, 902, 185, 46)
const UNLOCK_Y := 876.0

## 右页（坐标表 §3.2）
const RULE_Y := 192.0
const RULE_H := 2.0
const RULE_SHORT_W := 180.0
const BLOCK_TITLE_Y := 215.0
const BODY_Y := 258.0
const BODY_W := 607.0
const RULE1_Y := 400.0
const POINTS_TITLE_Y := 420.0
const POINTS_Y := 462.0
const POINTS_X := 1066.0
const POINTS_W := 599.0
const RULE2_Y := 645.0
const STORY_TITLE_Y := 665.0
const STORY_Y := 705.0
const STORY_X := 1066.0
const STORY_W := 599.0
const FOOTER_Y := 872.0
const LINE_PITCH := 44.0

const BODY_PX := 27.0
const BODY_PX_MIN := 22.0
const BODY_LINES_MAX := 4
const POINT_PX := 27.0
const POINT_PX_MIN := 22.0
const STORY_PX := 27.0
const MIN_PX := 20.0

## 印章：130×130，按下换成 _press 贴图并下移 3 设计像素
const STAMP_POS := Vector2(1490, 760)
const STAMP_SIZE := 130.0
const STAMP_SINK := 3.0

const BLOCK_TITLE_TEXT := "这张卡在说什么"
const STORY_TITLE_TEXT := "一句话记住"
const POINTS_TITLE_TEXT := "要点"
const FOOTER_TEXT := "科普作品，不构成医疗建议。"

## --codex-audit 扫这三章的全部卡
const AUDIT_CHAPTERS := [
	"res://data/chapter1.json",
	"res://data/chapter2.json",
	"res://data/chapter3.json",
]

var _chapter: DialogueData
var _cards: Dictionary = {}
var _references: Dictionary = {}
var _ids: Array[String] = []
var _index := 0
var _current := ""

var _print_mat: ShaderMaterial
## 每张卡片一套印制材质（黑/白位随图走，见 CARD_TONE）
var _print_mats: Dictionary = {}
var _photos: Dictionary = {}

var _left_header: Label
var _collect_progress: Label
var _specimen_photo: TextureRect
var _back: Button
var _prev_btn: Button
var _next_btn: Button
var _specimen_warm: TextureRect
var _card_name: Label
var _evidence_line: Label
var _refs_title: Label
var _ref_lines: Array[Label] = []
var _thumbs: Array[TextureRect] = []
var _thumbs_empty: Array[Label] = []
var _collect_line: Label
var _unlock_line: Label

var _page_no: Label
var _chapter_name: Label
var _block_title: Label
var _body: RichTextLabel
var _rule1: NinePatchRect
var _points_title: Label
var _points: Array[Label] = []
var _rule2: NinePatchRect
var _story_title: Label
var _story_text: Label
var _footer: Label
var _stamp: Button
var _stamp_view: TextureRect
var _stamp_text: Label


func _ready() -> void:
	visible = false
	z_index = 10
	# 印制处理：暖色双色调（美术 16:2x 定稿），gain/saturation/contrast 三条作废。
	# 深蓝图靠提亮只会变灰蓝，色相还在就还是「贴纸」；双色调把色相换成墨/纸两级。
	_print_mat = ShaderMaterial.new()
	_print_mat.shader = SHADER_PRINT
	_print_mat.set_shader_parameter("ink_color", Color("#241A12"))
	_print_mat.set_shader_parameter("paper_color", Color("#F1E2C6"))
	_print_mat.set_shader_parameter("black_point", TONE_FALLBACK.x)
	_print_mat.set_shader_parameter("white_point", TONE_FALLBACK.y)
	_print_mat.set_shader_parameter("gamma_lift", 0.88)
	_print_mat.set_shader_parameter("chroma_mix", 0.06)
	_print_mat.set_shader_parameter("gain", 1.0)
	for key in CARD_PHOTO.keys():
		var tex_name := str(CARD_PHOTO[key])
		var path := "res://assets/art/bg/points/%s.png" % tex_name
		if ResourceLoader.exists(path):
			var src: Texture2D = load(path)
			var at := AtlasTexture.new()
			at.atlas = src
			at.region = _crop_rect(tex_name, src.get_size())
			_photos[str(key)] = at
			# 黑/白位从**实际取景框**里实测（p2/p98），不再用写死的 CARD_TONE：
			# 那张表是按旧的取景框量的，一换取景框就对不上——pt_ledger 就是这么被压成
			# 一整块近墨色（实测画面 (35,33,36)，纸面 231），照片在册子里根本读不出来。
			var tone := _tone_from_region(src, at.region)
			_print_mats[str(key)] = _make_print_mat(tone.x, tone.y, tone.z)
	_build()


## 一张图一套材质：黑白位随图走，其余参数与主材质一致
func _make_print_mat(bp: float, wp: float, gamma: float = 0.88) -> ShaderMaterial:
	var mm := ShaderMaterial.new()
	mm.shader = SHADER_PRINT
	mm.set_shader_parameter("ink_color", Color("#241A12"))
	mm.set_shader_parameter("paper_color", Color("#F1E2C6"))
	mm.set_shader_parameter("black_point", bp)
	mm.set_shader_parameter("white_point", wp)
	mm.set_shader_parameter("gamma_lift", gamma)
	mm.set_shader_parameter("chroma_mix", 0.06)
	mm.set_shader_parameter("gain", 1.0)
	return mm


## 从取景框实测三段：黑位 p2、白位 p98、以及一条「把平均亮度抬到纸面中间」的 gamma。
## 为什么不能只靠 CARD_TONE 那张表：表是按旧取景框量的，改一次取景就整体错位。
## 为什么光有 p2/p98 还不够：这两张深图 98% 的像素都挤在黑位附近，黑白位再准，
## 映射完仍是一块近墨色（实测标本窗 rgb(0.155,0.147,0.146)、纸面 0.91）——
## 照片是「印在册子上」还是「一块黑」，差的就是这条按平均亮度反解的 gamma。
func _tone_from_region(src: Texture2D, region: Rect2) -> Vector3:
	var img := src.get_image()
	if img == null:
		return Vector3(TONE_FALLBACK.x, TONE_FALLBACK.y, 0.88)
	var want := Rect2i(Vector2i(region.position), Vector2i(region.size))
	var r := want.intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	if r.size.x <= 0 or r.size.y <= 0:
		return Vector3(TONE_FALLBACK.x, TONE_FALLBACK.y, 0.88)
	var sub := img.get_region(r)
	if sub.get_format() != Image.FORMAT_RGBA8:
		sub.convert(Image.FORMAT_RGBA8)
	sub.resize(64, 64, Image.INTERPOLATE_BILINEAR)
	var hist := PackedInt32Array()
	hist.resize(256)
	var sum := 0.0
	for y in 64:
		for x in 64:
			var c := sub.get_pixel(x, y)
			var l := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			hist[clampi(int(round(l * 255.0)), 0, 255)] += 1
			sum += l
	var total := 64 * 64
	var bp := _pct(hist, total, 0.02) / 255.0
	var wp := _pct(hist, total, 0.98) / 255.0
	if wp - bp < 0.05:
		return Vector3(TONE_FALLBACK.x, TONE_FALLBACK.y, 0.88)
	# 平均亮度归一化到 [0,1] 后的位置，再反解「让它落到 0.5」所需的 gamma
	var mean_l1 := clampf((sum / float(total) - bp) / (wp - bp), 0.02, 0.98)
	var gamma := clampf(log(0.5) / log(mean_l1), 0.30, 1.60)
	return Vector3(bp, wp, gamma)


func _pct(hist: PackedInt32Array, total: int, q: float) -> float:
	var target := maxi(1, int(round(float(total) * q)))
	var acc := 0
	for i in 256:
		acc += hist[i]
		if acc >= target:
			return float(i)
	return 255.0


func _print_mat_for(card_id: String) -> ShaderMaterial:
	if _print_mats.has(card_id):
		return _print_mats[card_id] as ShaderMaterial
	return _print_mat


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_right"):
		_turn_page(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left"):
		_turn_page(-1)
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 对外 API（签名不变）

func setup(chapter: DialogueData) -> void:
	if chapter == null:
		return
	_chapter = chapter
	_cards = chapter.get_section("science_cards")
	_references = chapter.get_section("references")
	_ids = _sorted_ids()


func open(card_id: String = "") -> void:
	visible = true
	if _chapter != null:
		setup(_chapter)
	_ids = _sorted_ids()
	if _ids.is_empty():
		visible = true
		return
	var target := card_id
	if target == "" or not _cards.has(target):
		target = _first_card_id()
	_index = maxi(0, _ids.find(target))
	_show_card(target)


func close() -> void:
	visible = false
	closed.emit()


func _first_card_id() -> String:
	return _ids[0] if not _ids.is_empty() else ""


func _sorted_ids() -> Array[String]:
	# 册子列全部卡：未收录的排进去显示 ？？？+「未解锁 · 剧情中遇到即解锁」，
	# 这是玩家「知道还有多少张没找到」的唯一入口。
	# ⚠️ 不要在这里按 is_card_unlocked 过滤——过滤后 --codex-audit 会一张卡都扫不到，
	# 打出 pass=0 fail=0 照样退出码 0，门禁看着是绿的其实什么都没查（11-01 踩过）。
	var ids: Array[String] = []
	for key in _cards.keys():
		ids.append(str(key))
	ids.sort()
	return ids


func _turn_page(step: int) -> void:
	if _ids.is_empty():
		return
	_index = wrapi(_index + step, 0, _ids.size())
	_show_card(_ids[_index])


# ---------------------------------------------------------------- 尺寸与量字工具

func _s(design: float) -> float:
	return design * ART_SCALE


## 字号：设计像素 → 逻辑像素（取整，避免半像素糊字）
func _fs(design_px: float) -> int:
	return int(round(design_px * ART_SCALE))


## 单行标签的行盒高度（设计像素）。**刻意不读 font.get_height()**：
## 节点还没进树时字体度量会被视口拉伸倍率「过采样」，同一字号能量出 1.46 与 2.1 两种倍率
## （页脚 22 号一度被测成 48px 高、底边越过 945）。固定 1.5 倍行盒才是确定的，
## 字形仍完整画在框内——Noto 的自然行盒就是 1.458 倍。
const LINE_BOX := 1.5


func _line_h(_font: Font, design_px: float) -> float:
	return design_px * LINE_BOX


## 单行文字宽度（设计像素）
func _text_w(text: String, font: Font, design_px: float) -> float:
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs(design_px)).x / ART_SCALE


## 折行后的行数（与 Label/RichTextLabel 用同一套 TextServer 断行规则）
func _wrap_lines(text: String, font: Font, design_px: float, design_w: float) -> int:
	if text.strip_edges() == "":
		return 1
	var one_line := font.get_height(_fs(design_px))
	if one_line <= 0.0:
		return 1
	var size := font.get_multiline_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, _s(design_w)), _fs(design_px))
	return maxi(1, int(round(size.y / one_line)))


## 单行放不下就逐像素降字号；返回实际用的设计字号
func _fit_px(text: String, font: Font, max_w: float, start_px: float, min_px: float) -> float:
	var px := start_px
	while px > min_px and _text_w(text, font, px) > max_w:
		px -= 1.0
	return px


# ---------------------------------------------------------------- 节点工厂

func _rect(parent: Node, name: String, pos: Vector2, size: Vector2) -> Control:
	var c := Control.new()
	c.name = name
	c.position = Vector2(_s(pos.x), _s(pos.y))
	c.size = Vector2(_s(size.x), _s(size.y))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


func _tex(parent: Node, name: String, tex: Texture2D, pos: Vector2, size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.name = name
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.position = Vector2(_s(pos.x), _s(pos.y))
	t.size = Vector2(_s(size.x), _s(size.y))
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


## 标本照片层：三层印制的第 1 层（提亮 + 压饱和）；居中裁方由父级 clip_contents 兜住
func _photo(parent: Node, name: String, size: Vector2) -> TextureRect:
	var t := _tex(parent, name, null, Vector2.ZERO, size)
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.material = _print_mat
	return t


func _label(parent: Node, name: String, text: String, x: float, top_y: float, width: float,
		design_px: float, color: Color, serif := false, bold := false) -> Label:
	var font: Font = FONT_SERIF if serif else (FONT_SANS_BOLD if bold else FONT_SANS)
	var l := Label.new()
	l.name = name
	l.position = Vector2(_s(x), _s(top_y))
	# 顺序要紧：先挂字体/字号，再塞文字，最后等进树后定 size。
	# Label 的最小尺寸是在设置 text 那一刻按当时字号算的；先 text 后 override 会拿主题
	# 默认字号（22）算出一个偏高的最小尺寸，控件高度被永久顶高（页脚 22 号一度量成 48px，
	# 底边 956 > 945）。代价是这行注释看着啰嗦，换来的是 Rect2 可复现。
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", _fs(design_px))
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", 0)
	l.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = text
	parent.add_child(l)
	l.size = Vector2(_s(width), _s(_line_h(font, design_px)))
	return l


## 墨线：rule_ink 是 600×12 的 9-patch，左右各留 24 不拉伸，显示高度 2
func _rule(parent: Node, name: String, x: float, y: float, width: float) -> NinePatchRect:
	var r := NinePatchRect.new()
	r.name = name
	r.texture = TEX_RULE
	r.patch_margin_left = 24
	r.patch_margin_right = 24
	r.patch_margin_top = 0
	r.patch_margin_bottom = 0
	r.position = Vector2(_s(x), _s(y))
	r.size = Vector2(_s(width), _s(RULE_H))
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r


# ---------------------------------------------------------------- 搭版面

func _build() -> void:
	_tex(self, "Bg", TEX_PLATE, Vector2.ZERO, Vector2(1920, 1080))
	_build_left_page()
	_build_right_page()
	_build_stamp()
	_build_back()
	_build_pager()


func _build_left_page() -> void:
	_left_header = _label(self, "LeftHeader", "菌志 · 标本册", BAND_L_X0, LEFT_HEADER_Y, 300, 23, INK_HEADER)
	_collect_progress = _label(self, "CollectProgress", "", BAND_L_X1 - 300.0, LEFT_HEADER_Y,
		300, 23, INK_HEADER)
	_collect_progress.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	# 标本：图片层（提亮+压饱和）→ 暖调罩 → 装裱框，三层缺一就变回「贴纸」
	var clip := _rect(self, "SpecimenClip", SPECIMEN_WINDOW.position, SPECIMEN_WINDOW.size)
	clip.clip_contents = true
	_specimen_photo = _photo(clip, "SpecimenPhoto", SPECIMEN_WINDOW.size)
	_specimen_warm = _tex(self, "SpecimenWarm", TEX_SPECIMEN_WARM,
		SPECIMEN_WINDOW.position, SPECIMEN_WINDOW.size)
	_specimen_warm.modulate.a = 0.12
	_tex(self, "SpecimenFrame", TEX_SPECIMEN_FRAME, SPECIMEN_FRAME.position, SPECIMEN_FRAME.size)

	_card_name = _label(self, "CardName", "", BAND_L_X0, NAME_Y, BAND_L_X1 - BAND_L_X0,
		NAME_PX, INK_NAME, true)
	_evidence_line = _label(self, "EvidenceLine", "", BAND_L_X0, EVIDENCE_Y, BAND_L_X1 - BAND_L_X0,
		24, INK_META)

	# 三张缩略图（坐标表 §3.1）：框 + 图 + 暖调罩，三格都装真图。
	# 上一版把这一排删了、换一行 PMID 文字，被判「缩略图不是修好，是图没了」——现在装回来。
	for i in 3:
		var tx := BAND_L_X0 + float(i) * THUMB_PITCH
		var tclip := _rect(self, "ThumbClip%d" % i,
			Vector2(tx + THUMB_INSET, THUMB_Y + THUMB_INSET), THUMB_SIZE - Vector2(THUMB_INSET * 2.0, THUMB_INSET * 2.0))
		tclip.clip_contents = true
		var ph := _tex(tclip, "ThumbPhoto%d" % i, null, Vector2.ZERO,
			THUMB_SIZE - Vector2(THUMB_INSET * 2.0, THUMB_INSET * 2.0))
		ph.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		ph.material = _print_mat
		_thumbs.append(ph)
		var warm := _tex(self, "ThumbWarm%d" % i, TEX_THUMB_WARM,
			Vector2(tx + THUMB_INSET, THUMB_Y + THUMB_INSET), THUMB_SIZE - Vector2(THUMB_INSET * 2.0, THUMB_INSET * 2.0))
		warm.modulate.a = 0.10
		_tex(self, "ThumbFrame%d" % i, TEX_THUMB_FRAME, Vector2(tx, THUMB_Y), THUMB_SIZE)
		_thumbs_empty.append(_label(self, "ThumbEmpty%d" % i, "未采集",
			tx + THUMB_INSET, THUMB_Y + 44.0, THUMB_SIZE.x - THUMB_INSET * 2.0, 18, INK_META))
		_thumbs_empty[i].horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	# 「文献」压成一行，放在缩略图下面（18px，不低于 1080p 下限）：sources 是卡号不是图号，
	# 所以显示的是那条引文的 PMID + 年份，而不是把 S3 这种内部编号丢给玩家看。
	_refs_title = _label(self, "RefsTitle", "文献", BAND_L_X0, REFS_LINE_Y, 60, 18, INK_BLOCK, true)
	_ref_lines.append(_label(self, "RefLine0", "", BAND_L_X0 + 62.0, REFS_LINE_Y,
		BAND_L_X1 - BAND_L_X0 - 62.0, 18, INK_META))

	_collect_line = _label(self, "CollectLine", "", BAND_L_X0, COLLECT_Y, BAND_L_X1 - BAND_L_X0,
		22, INK_META)
	_unlock_line = _label(self, "UnlockLine", "", BAND_L_X0, UNLOCK_Y, BAND_L_X1 - BAND_L_X0,
		22, INK_META)


func _build_right_page() -> void:
	_page_no = _label(self, "PageNo", "", BAND_R_X0, BAND_TOP, 200, 23, INK_HEADER)
	_chapter_name = _label(self, "ChapterName", "", BAND_R_X1 - 400.0, BAND_TOP, 400, 23, INK_HEADER)
	_chapter_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rule(self, "HeaderRule", BAND_R_X0, RULE_Y, BAND_R_X1 - BAND_R_X0)

	_block_title = _label(self, "BlockTitle", BLOCK_TITLE_TEXT, BAND_R_X0, BLOCK_TITLE_Y, BODY_W,
		28, INK_BLOCK, true)

	_body = RichTextLabel.new()
	_body.name = "Body"
	_body.position = Vector2(_s(BAND_R_X0), _s(BODY_Y))
	_body.size = Vector2(_s(BODY_W), _s(LINE_PITCH * BODY_LINES_MAX))
	_body.bbcode_enabled = false
	_body.fit_content = false
	_body.scroll_active = false
	_body.clip_contents = false
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.add_theme_font_override("normal_font", FONT_SANS)
	_body.add_theme_font_size_override("normal_font_size", _fs(BODY_PX))
	_body.add_theme_color_override("default_color", INK_NAME)
	# 主题里 RichTextLabel 的 normal StyleBox 带内容边距，会把「正文块高」虚增 6 逻辑像素，
	# 4 行就顶到 180 设计像素（上限 176）；清掉它，正文高度才等于行盒本身
	_body.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)

	_rule1 = _rule(self, "Rule1", BAND_R_X0, RULE1_Y, RULE_SHORT_W)
	_points_title = _label(self, "PointsTitle", POINTS_TITLE_TEXT, BAND_R_X0, POINTS_TITLE_Y,
		BODY_W, 28, INK_BLOCK, true)
	for i in 2:
		_points.append(_label(self, "Point%d" % i, "", POINTS_X, POINTS_Y + float(i) * LINE_PITCH,
			POINTS_W, POINT_PX, INK_NAME))

	_rule2 = _rule(self, "Rule2", BAND_R_X0, RULE2_Y, RULE_SHORT_W)
	_story_title = _label(self, "StoryTitle", STORY_TITLE_TEXT, BAND_R_X0, STORY_TITLE_Y,
		BODY_W, 28, INK_BLOCK, true)
	_story_text = _label(self, "StoryText", "", STORY_X, STORY_Y, STORY_W, STORY_PX, INK_STORY)
	_story_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	_footer = _label(self, "Footer", FOOTER_TEXT, BAND_R_X0, FOOTER_Y, BODY_W, 22, INK_HEADER)


## 纸签形态与翻页签同一套：纸张底 + 1px 深描边 + 2px 下方投影 + 悬停抬 1px / 按下沉 2px。
func _build_back() -> void:
	_back = _paper_tag("‹ 返回", BACK_RECT)
	_back.name = "BackButton"
	_back.pressed.connect(close)

## 翻页：两张纸签（左页「‹ 上一张」、右页「下一张 ›」）+ 方向键。
func _build_pager() -> void:
	_prev_btn = _paper_tag("‹ 上一张", Rect2(TAG_PREV_X, PAGER_Y, TAG_SIZE.x, TAG_SIZE.y))
	_prev_btn.pressed.connect(_turn_page.bind(-1))
	_next_btn = _paper_tag("下一张 ›", Rect2(TAG_NEXT_X, PAGER_Y, TAG_SIZE.x, TAG_SIZE.y))
	_next_btn.pressed.connect(_turn_page.bind(1))


## 现在只有一个字：没有底、没有边框、没有投影、没有圆角——悬停提亮、按下沉 1px 就够。
func _paper_tag(text: String, rect: Rect2) -> Button:
	var b := Button.new()
	b.name = "Tag_" + text
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.position = Vector2(_s(rect.position.x), _s(rect.position.y))
	b.size = Vector2(_s(rect.size.x), _s(rect.size.y))
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.add_theme_font_override("font", FONT_SERIF)
	b.add_theme_font_size_override("font_size", _fs(22.0))
	b.add_theme_color_override("font_color", Color("#3A2413"))
	b.add_theme_color_override("font_hover_color", Color("#8A4E14"))
	b.add_theme_color_override("font_focus_color", Color("#3A2413"))
	b.add_theme_color_override("font_pressed_color", Color("#20130A"))
	b.add_theme_color_override("font_disabled_color", Color("#8E8579"))
	b.text = text
	var rest_y := b.position.y
	b.mouse_entered.connect(func() -> void: b.position.y = rest_y - _s(1.0))
	b.mouse_exited.connect(func() -> void: b.position.y = rest_y)
	b.button_down.connect(func() -> void: b.position.y = rest_y + _s(1.0))
	b.button_up.connect(func() -> void: b.position.y = rest_y)
	add_child(b)
	return b

func _build_stamp() -> void:
	_stamp = Button.new()
	_stamp.name = "UnlockStamp"
	_stamp.position = Vector2(_s(STAMP_POS.x), _s(STAMP_POS.y))
	_stamp.size = Vector2(_s(STAMP_SIZE), _s(STAMP_SIZE))
	_stamp.flat = true
	_stamp.focus_mode = Control.FOCUS_NONE
	_stamp.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		_stamp.add_theme_stylebox_override(state, empty)
	_stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_stamp)

	_stamp_view = TextureRect.new()
	_stamp_view.name = "View"
	_stamp_view.texture = TEX_STAMP
	_stamp_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_stamp_view.stretch_mode = TextureRect.STRETCH_SCALE
	_stamp_view.size = _stamp.size
	_stamp_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp.add_child(_stamp_view)

	_stamp_text = Label.new()
	_stamp_text.name = "StampText"
	_stamp_text.text = "解锁"
	_stamp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stamp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_stamp_text.position = Vector2(_s(10), _s(38))
	_stamp_text.size = Vector2(_s(110), _s(54))
	_stamp_text.add_theme_font_override("font", FONT_SERIF)
	_stamp_text.add_theme_font_size_override("font_size", _fs(28))
	_stamp_text.add_theme_color_override("font_color", INK_STAMP)
	_stamp_text.add_theme_color_override("font_outline_color", Color("#5A1A12"))
	_stamp_text.add_theme_constant_override("outline_size", 2)
	_stamp_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamp.add_child(_stamp_text)

	_stamp.mouse_entered.connect(_stamp_state.bind("hover"))
	_stamp.mouse_exited.connect(_stamp_state.bind("normal"))
	_stamp.button_down.connect(_stamp_state.bind("pressed"))
	_stamp.button_up.connect(_stamp_state.bind("normal"))
	_stamp.pressed.connect(func() -> void: _turn_page(1))


## 印章三态：悬停换 _hover、按下换 _press 且下移 3 设计像素、移出复原
func _stamp_state(state: String) -> void:
	match state:
		"hover":
			_stamp_view.texture = TEX_STAMP_HOVER
			_stamp_view.position.y = 0.0
		"pressed":
			_stamp_view.texture = TEX_STAMP_PRESS
			_stamp_view.position.y = _s(STAMP_SINK)
		_:
			_stamp_view.texture = TEX_STAMP
			_stamp_view.position.y = 0.0


# ---------------------------------------------------------------- 内容填充（数据原样，不编造）

func _show_card(card_id: String, force_unlocked: int = -1) -> void:
	if not _cards.has(card_id):
		return
	_current = card_id
	_index = maxi(0, _ids.find(card_id))
	var card: Dictionary = _cards[card_id]
	var unlocked := GameState.is_card_unlocked(card_id) if force_unlocked < 0 else force_unlocked == 1
	var total := maxi(_ids.size(), 1)

	_page_no.text = "%02d / %02d" % [_index + 1, total]
	_chapter_name.text = _chapter_title()

	# 收集进度（集卡语义的唯一读数）：已收录张数 / 本章总张数。
	# 只统计本章 _cards 里的 id，跨章不算——册子是分章的。
	var got := 0
	for key in _cards.keys():
		if GameState.is_card_unlocked(str(key)):
			got += 1
	_collect_progress.text = "已收录 %d / %d" % [got, _ids.size()]

	_refresh_specimen(card, unlocked)
	_refresh_refs(card, unlocked)
	_refresh_thumbs()

	if not unlocked:
		_set_name("？？？", NAME_PX)
		_evidence_line.text = ""
		_collect_line.text = ""
		_unlock_line.text = ""
		_unlock_line.visible = false
		_collect_line.text = _fit_into("未解锁 · 剧情中遇到即解锁", _collect_line, 22)
		_clear_right_page()
		_stamp.visible = false
		return

	# 卡名：46 起按宽度降号保一行（数据里最长 18 字，46 放不下）
	var title := str(card.get("title", card_id))
	var name_px := _fit_px(title, FONT_SERIF, BAND_L_X1 - BAND_L_X0, NAME_PX, NAME_MIN_PX)
	_set_name(title, name_px)

	_evidence_line.text = _fit_into(_evidence_text(card), _evidence_line, 24)
	# 状态行按门禁 §1 合成一行：已收录 · 采集于 第一章 油雨（单行二选一，不再拆两行）
	_collect_line.text = _fit_into("已收录 · 采集于 %s" % _chapter_title(), _collect_line, 22)
	_unlock_line.text = ""
	_unlock_line.visible = false

	_layout_right_page(card)

	_stamp.visible = true
	_stamp_state("normal")


## 卡名：字号自适应后按 46 号字行盒做垂直居中，视觉基线不跳
func _set_name(text: String, design_px: float) -> void:
	_card_name.text = text
	_card_name.add_theme_font_size_override("font_size", _fs(design_px))
	var h := _line_h(FONT_SERIF, design_px)
	var base_h := _line_h(FONT_SERIF, NAME_PX)
	_card_name.size = Vector2(_s(BAND_L_X1 - BAND_L_X0), _s(h))
	_card_name.position = Vector2(_s(BAND_L_X0), _s(NAME_Y + (base_h - h) * 0.5))


## 单行标签：放不下先降字号（不截断、不加省略号）
func _fit_into(text: String, label: Label, start_px: float) -> String:
	var px := _fit_px(text, FONT_SANS, label.size.x / ART_SCALE, start_px, MIN_PX)
	label.add_theme_font_size_override("font_size", _fs(px))
	label.size.y = _s(_line_h(FONT_SANS, px))
	return text


func _clear_right_page() -> void:
	_block_title.visible = false
	_body.visible = false
	_rule1.visible = false
	_points_title.visible = false
	for p in _points:
		p.visible = false
	_rule2.visible = false
	_story_title.visible = false
	_story_text.visible = false


func _layout_right_page(card: Dictionary) -> void:
	_block_title.visible = true
	_body.visible = true
	_rule1.visible = true
	_points_title.visible = true
	_rule2.visible = true
	_story_title.visible = true
	_story_text.visible = true

	# ── 块一：正文（全文不截断，放不下先降字号，行高锁 44）
	# 高度用 RichTextLabel 自己算出来的内容高（set_text 之后同步可取），不用我猜折行
	var text := str(card.get("text", ""))
	var body_px := BODY_PX
	var content := 0.0
	while true:
		_body.add_theme_font_size_override("normal_font_size", _fs(body_px))
		var gap: float = round(_s(LINE_PITCH) - FONT_SANS.get_height(_fs(body_px)))
		_body.add_theme_constant_override("line_separation", int(maxf(gap, 0.0)))
		_body.text = text
		content = _body.get_content_height() / ART_SCALE
		if content <= BODY_LINES_MAX * LINE_PITCH + 0.5 or body_px <= BODY_PX_MIN:
			break
		body_px -= 1.0
	_body.size = Vector2(_s(BODY_W), _s(maxf(content, LINE_PITCH)))

	# 正文超过 3 行时，后面三块按 44 的整数倍整体下移（表上那组坐标就是「3 行正文」的基准）
	var extra := maxf(0.0, content - LINE_PITCH * 3.0)

	# ── 块二：要点（boundary 按「；」拆 1–2 条，每条一行；单条放不下先降字号）
	var parts := _split_points(str(card.get("boundary", "")))
	_rule1.position.y = _s(RULE1_Y + extra)
	_points_title.position.y = _s(POINTS_TITLE_Y + extra)
	var y := POINTS_Y + extra
	for i in _points.size():
		var p := _points[i]
		if i >= parts.size():
			p.visible = false
			continue
		p.visible = true
		var t := "· " + parts[i]
		p.text = t
		p.autowrap_mode = TextServer.AUTOWRAP_OFF
		var px := _fit_px(t, FONT_SANS, POINTS_W, POINT_PX, POINT_PX_MIN)
		var n := _wrap_lines(t, FONT_SANS, px, POINTS_W)
		if n > 1:
			p.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var gap_p := int(round(_s(LINE_PITCH) - FONT_SANS.get_height(_fs(px))))
		p.add_theme_font_size_override("font_size", _fs(px))
		p.add_theme_constant_override("line_spacing", maxi(gap_p, 0))
		p.size = Vector2(_s(POINTS_W), _s(LINE_PITCH * float(n)))
		p.position = Vector2(_s(POINTS_X), _s(y))
		y += LINE_PITCH * float(n)

	# ── 块三：一句话记住（oneline，只在这里出现一次）
	var rule2_y := maxf(RULE2_Y + extra, y + 16.0)
	_rule2.position.y = _s(rule2_y)
	_story_title.position.y = _s(rule2_y + (STORY_TITLE_Y - RULE2_Y))
	var story := str(card.get("oneline", ""))
	var story_px := STORY_PX
	var story_lines := _wrap_lines(story, FONT_SANS, story_px, STORY_W)
	while story_lines > 1 and story_px > 22.0:
		story_px -= 1.0
		story_lines = _wrap_lines(story, FONT_SANS, story_px, STORY_W)
	_story_text.add_theme_font_size_override("font_size", _fs(story_px))
	_story_text.text = story
	var gap_s := int(round(_s(LINE_PITCH) - FONT_SANS.get_height(_fs(story_px))))
	_story_text.add_theme_constant_override("line_spacing", maxi(gap_s, 0))
	_story_text.size = Vector2(_s(STORY_W), _s(LINE_PITCH * float(story_lines)))
	_story_text.position = Vector2(_s(STORY_X), _s(rule2_y + (STORY_Y - RULE2_Y)))


## 要点：boundary 按中英文分号拆；超两条时把余下的并进第二条（不丢内容）
func _split_points(text: String) -> Array[String]:
	var out: Array[String] = []
	for chunk in text.split("；", true):
		for sub in chunk.split(";", true):
			var s := sub.strip_edges()
			if s != "":
				out.append(s)
	if out.size() > 2:
		var tail := out[1]
		for i in range(2, out.size()):
			tail += "；" + out[i]
		out.resize(2)
		out[1] = tail
	return out


## 证据行：证据等级 + 研究类型（type 截到「（」之前，pubtype 之类的文献元数据不进玩家正文区）
func _evidence_text(card: Dictionary) -> String:
	var evidence := str(card.get("evidence", ""))
	var kind := str(card.get("type", ""))
	var paren := kind.find("（")
	if paren > 0:
		kind = kind.substr(0, paren)
	kind = kind.strip_edges()
	var text := "证据等级 %s" % evidence
	if kind != "":
		text += " · " + kind
	return text


# ---------------------------------------------------------------- 标本与缩略图

func _crop_rect(tex_name: String, tex_size: Vector2) -> Rect2:
	if CARD_CROP.has(tex_name):
		var r: Rect2 = CARD_CROP[tex_name]
		return r.intersection(Rect2(Vector2.ZERO, tex_size))
	var side := minf(minf(640.0, tex_size.x), tex_size.y)
	return Rect2((tex_size - Vector2(side, side)) * 0.5, Vector2(side, side))


func _card_photo(card_id: String) -> Texture2D:
	if not _photos.has(card_id):
		return null
	return _photos[card_id] as Texture2D


func _refresh_specimen(_card: Dictionary, unlocked: bool) -> void:
	var tex := _card_photo(_current) if unlocked else null
	_specimen_photo.texture = tex
	_specimen_photo.visible = tex != null
	# 每张图一套黑白位（CARD_TONE），不灌进材质就是 shader 默认 0.10/0.92 → 深图全黑
	_specimen_photo.material = _print_mat_for(_current)


## 「文献」块：sources 存的是卡号（S3/S4…），不是图号——所以这里显示的是 references
## 里那条真实引文的首作者 + 年份 + PMID，而不是把 S3 这种内部编号丢给玩家看。
func _refresh_refs(card: Dictionary, unlocked: bool) -> void:
	var srcs: Array = card.get("sources", [])
	var line := ""
	if unlocked:
		for i in mini(srcs.size(), 3):
			line = _ref_line(str(srcs[i]))
			if line != "":
				break
		if srcs.size() > 1:
			line += "　等 %d 篇" % srcs.size()
	_refs_title.visible = unlocked and line != ""
	if _ref_lines.size() > 0:
		_ref_lines[0].visible = unlocked and line != ""
		_ref_lines[0].text = _fit_into(line, _ref_lines[0], 18) if line != "" else ""


## 三张缩略图：按「当前卡 + 后面两张」取图，一格一张真图。
## 未解锁的格子写「未采集」，**不留空框**——空框正是上一轮被退回来的那个问题。
func _refresh_thumbs() -> void:
	var pool: Array[String] = []
	for id in _sorted_ids():
		if GameState.is_card_unlocked(str(id)):
			pool.append(str(id))
	# 从当前这张开始往后轮着取，保证三格都是「已收录」的标本——格子里放别人的图也不该是空的
	var start := pool.find(_current)
	if start < 0:
		start = 0
	for i in _thumbs.size():
		var id := ""
		if pool.size() > 0:
			id = pool[(start + i) % pool.size()]
		var tex: Texture2D = _card_photo(id)
		_thumbs[i].texture = tex
		_thumbs[i].visible = tex != null
		_thumbs[i].material = _print_mat_for(id)
		_thumbs_empty[i].visible = tex == null


## 一条引文压成一行：首作者（多位加「等」）+ 年份 + PMID
func _ref_line(rid: String) -> String:
	var raw := str(_references.get(rid, "")).strip_edges()
	if raw == "":
		return ""
	var pmid := ""
	var p := raw.find("PMID")
	if p >= 0:
		pmid = raw.substr(p + 4).strip_edges()
		raw = raw.substr(0, p).strip_edges()
	var year := ""
	var re := RegEx.new()
	re.compile("(19|20)[0-9][0-9]")
	var m := re.search(raw)
	if m != null:
		year = m.get_string()
	var author := raw.split(".")[0].strip_edges()
	if author.contains(","):
		author = author.split(",")[0].strip_edges() + " 等"
	# 一行只放得下 ~26 字：有 PMID 就只报「文献号 + 年份」，把作者压成兜底，
	# 否则 58 字的整条引文会被 Label 的最小尺寸顶宽、直接越出安全带。
	var parts: Array[String] = []
	if pmid != "":
		parts.append("PMID " + pmid)
	if year != "":
		parts.append(year)
	if parts.is_empty() and author != "":
		parts.append(author)
	return " · ".join(parts)


func _chapter_title() -> String:
	if _chapter == null:
		return ""
	return str(_chapter.raw.get("title", ""))


# ---------------------------------------------------------------- 运行时自检（--codex-audit）

## 打印每个文字控件的 rect / need_w / clipped / spine_hits，末行 SUMMARY。返回 FAIL 条数。
func audit_all() -> int:
	var was_visible := visible
	visible = true
	var pass_n := 0
	var fail_n := 0
	var spine_hits := 0
	var overflow := 0
	var clipped := 0
	var bottom_max := 0.0
	for path in AUDIT_CHAPTERS:
		var data := DialogueData.load_file(str(path))
		if data == null:
			continue
		setup(data)
		if _cards.is_empty():
			print("[CODEX_AUDIT] %s 无 science_cards，跳过" % str(path).get_file())
			continue
		print("[CODEX_AUDIT] == %s cards=%d" % [str(path).get_file(), _cards.size()])
		for cid in _ids:
			for state in [1, 0]:
				_show_card(cid, state)
				await get_tree().process_frame
				var res: Dictionary = _audit_page(cid, state)
				pass_n += int(res["pass"])
				fail_n += int(res["fail"])
				spine_hits += int(res["spine"])
				overflow += int(res["overflow"])
				clipped += int(res["clipped"])
				bottom_max = maxf(bottom_max, float(res["bottom_max"]))
	print("[CODEX_AUDIT] SUMMARY pass=%d fail=%d spine_hits=%d overflow=%d clipped=%d bottom_max=%.1f" % [
		pass_n, fail_n, spine_hits, overflow, clipped, bottom_max])
	visible = was_visible
	return fail_n


func _audit_page(cid: String, unlocked: int) -> Dictionary:
	var res := {"pass": 0, "fail": 0, "spine": 0, "overflow": 0, "clipped": 0, "bottom_max": 0.0}
	var tag := "%s/%s" % [cid, "U" if unlocked == 1 else "L"]
	for entry in _audit_targets():
		var n: Control = entry["node"]
		if n == null or not n.visible:
			continue
		var band: String = entry["band"]
		var x0 := BAND_L_X0 if band == "L" else BAND_R_X0
		var x1 := BAND_L_X1 if band == "L" else BAND_R_X1
		var r := _design_rect(n)
		var text := ""
		if n is Label or n is RichTextLabel:
			text = str(n.get("text"))
		var wrap := n is RichTextLabel or (n is Label and (n as Label).autowrap_mode != TextServer.AUTOWRAP_OFF)
		var need := 0.0
		var is_clipped := false
		if wrap:
			need = r.size.x
			if _wrapped_height_design(n, text) > r.size.y + 1.0:
				is_clipped = true
			if n is RichTextLabel and (n as RichTextLabel).get_content_height() / ART_SCALE > r.size.y + 1.0:
				is_clipped = true
		else:
			var f: Font = n.get_theme_font("font")
			var px := float(n.get_theme_font_size("font_size")) / ART_SCALE
			if f != null and text != "":
				need = _text_w(text, f, px)
			is_clipped = need > r.size.x + 0.5
		var ok := true
		if r.position.x < x0 - 0.5 or r.end.x > x1 + 0.5:
			ok = false
			res["overflow"] = int(res["overflow"]) + 1
		if r.end.y > BAND_BOTTOM + 0.5 or r.position.y < BAND_TOP - 0.5:
			ok = false
			res["overflow"] = int(res["overflow"]) + 1
		if r.intersects(Rect2(SPINE_X0, 0, SPINE_X1 - SPINE_X0, 1080)):
			ok = false
			res["spine"] = int(res["spine"]) + 1
		if is_clipped:
			ok = false
			res["clipped"] = int(res["clipped"]) + 1
		if ok:
			res["pass"] = int(res["pass"]) + 1
		else:
			res["fail"] = int(res["fail"]) + 1
		res["bottom_max"] = maxf(float(res["bottom_max"]), r.end.y)
		var fs_design := 0.0
		var need_h := 0.0
		if n is Label:
			fs_design = float((n as Label).get_theme_font_size("font_size")) / ART_SCALE
			var f2: Font = (n as Label).get_theme_font("font")
			need_h = f2.get_height(_fs(fs_design)) / ART_SCALE if f2 != null else 0.0
		elif n is RichTextLabel:
			fs_design = float((n as RichTextLabel).get_theme_font_size("normal_font_size")) / ART_SCALE
			need_h = (n as RichTextLabel).get_content_height() / ART_SCALE
		print("[CODEX_AUDIT] %s %s rect=(%.1f,%.1f,%.1f,%.1f) min=(%.1f,%.1f) text_len=%d need_w=%.1f need_h=%.1f fs=%.1f clipped=%d ok=%d%s" % [
			tag, str(n.name), r.position.x, r.position.y, r.size.x, r.size.y,
			n.get_combined_minimum_size().x * DESIGN, n.get_combined_minimum_size().y * DESIGN,
			text.length(), need, need_h, fs_design, 1 if is_clipped else 0, 1 if ok else 0,
			" wrap=1" if wrap else ""])
	return res


func _audit_targets() -> Array:
	var out: Array = []
	for n in [_left_header, _collect_progress, _card_name, _evidence_line, _collect_line, _unlock_line,
			_refs_title]:
		out.append({"node": n, "band": "L"})
	for rl in _ref_lines:
		out.append({"node": rl, "band": "L"})
	for n in [_page_no, _chapter_name, _block_title, _body, _points_title,
			_story_title, _story_text, _footer, _stamp_text]:
		out.append({"node": n, "band": "R"})
	for p in _points:
		out.append({"node": p, "band": "R"})
	return out


func _wrapped_height_design(n: Control, text: String) -> float:
	if text.strip_edges() == "":
		return 0.0
	var font: Font
	var px: int
	if n is RichTextLabel:
		font = n.get_theme_font("normal_font")
		px = n.get_theme_font_size("normal_font_size")
	else:
		font = n.get_theme_font("font")
		px = n.get_theme_font_size("font_size")
	if font == null:
		return 0.0
	var size := font.get_multiline_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, n.size.x), px)
	return size.y


func _design_rect(c: Control) -> Rect2:
	var r := c.get_global_rect()
	return Rect2(r.position * DESIGN, r.size * DESIGN)



