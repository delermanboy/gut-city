class_name ChapterCard
extends Control
## 章节卡（1280×720 设计空间）—— 风格模板 + 逐章特效
##
## 字形全部由引擎字体渲染（NotoSerifSC-Bold → SubViewport），shader 只做材质与特效，
##
## 三板式：
##   1) 章号「第一章」26–27px 宽字距冷灰，单独一行
##   2) 中间一道细线 / 小印章 / 装饰纹
##   3) 章名「油雨」96–120px NotoSerifSC-Bold，带描边 + 外发光 + 刻痕噪点
##   + 右下角落款「菌邻城下 · 断代纪事」15px 宽字距暖灰
##
## 用法：
##   var card := ChapterCard.new()
##   card.style_name = "stele"          # stele / plank / ink
##   card.setup({"num":"第一章","name":"油雨","sub":"菌邻城下 · 断代纪事","effect":"oil"})
##   add_child(card)                    # _ready 里建树，随后 card.apply(t) 逐帧求值
##
## 参数表见 docs/art/章节卡字形方案-v1.md

const W := 1280.0
const H := 720.0

const FONT_PATH := "res://assets/fonts/NotoSerifSC-Bold.otf"
const SH_TITLE := "res://assets/shaders/chapter_title_fx.gdshader"
const SH_BG := "res://assets/shaders/chapter_card_bg.gdshader"

const SS := 2.0                  # 标题图层超采样倍率（字号 ×2 渲染再缩回，边缘才不糊）
const TITLE_SIZE := 118          # 章名字号（96–120 区间，用户嫌素 → 取偏大值）
const TITLE_RECT := Rect2(80, 282, 1120, 210)
const TRACKING := 8              # 字距（96–120px 档建议 +6 ~ +10）

const NUM_SIZE := 27
const NUM_TRACKING := 14
const NUM_Y := 236.0
const DIV_Y := 288.0
const SUB_SIZE := 15
const SUB_TRACKING := 8          # 落款字距（名字变长后 +6 → +8，仍落在 360px 框内）
const OUTLINE_PX := 3.5          # 深墨外描边（3–4px）
const HINT_SIZE := 14

# ---- 三版风格参数（★ 换版只改这里）----
const STYLES := {
	"stele": {
		"title": "碑刻",
		"bg": {"style": 0, "base_color": Color("#0B0F14"), "alt_color": Color("#1A2027"),
			"wash_color": Color("#C9862E"), "wash_strength": 0.07, "grain_amount": 0.14,
			"vignette": 0.62, "texture_scale": 1.0},
		"fill_color": Color("#6E6656"),
		"outline_color": Color("#0B141F"),
		"glow_color": Color("#C9862E"),
		"glow_strength": 0.40, "glow_radius": 26.0,
		"carve": 0.55, "grain": 0.34, "dry_brush": 0.0, "char_burn": 0.0,
		"num_color": Color("#8FA3B8"), "sub_color": Color("#9C9384"),
		"ornament": "diamond",
		"oil_color": Color("#D98F29"), "oil_strength": 0.92,
		"frame_color": Color("#2B3745"),
	},
	"plank": {
		"title": "木牌",
		"bg": {"style": 1, "base_color": Color("#3E2415"), "alt_color": Color("#5A3620"),
			"wash_color": Color("#C9862E"), "wash_strength": 0.10, "grain_amount": 0.18,
			"vignette": 0.70, "texture_scale": 1.15},
		"fill_color": Color("#E9DDBE"),
		"outline_color": Color("#1C0E04"),
		"glow_color": Color("#E0A24A"),
		"glow_strength": 0.58, "glow_radius": 24.0,
		"carve": 0.0, "grain": 0.22, "dry_brush": 0.0, "char_burn": 1.0,
		"num_color": Color("#C9A876"), "sub_color": Color("#C0A983"),
		"ornament": "nail",
		"oil_color": Color("#FFB84A"), "oil_strength": 0.88,
		"frame_color": Color("#33190C"),
	},
	"ink": {
		"title": "墨书",
		"bg": {"style": 2, "base_color": Color("#E7DFC9"), "alt_color": Color("#D9CEB2"),
			"wash_color": Color("#3A342A"), "wash_strength": 0.05, "grain_amount": 0.10,
			"vignette": 0.40, "texture_scale": 1.0},
		"fill_color": Color("#14181C"),
		"outline_color": Color("#0B141F"),
		"glow_color": Color("#8A6A3A"),
		"glow_strength": 0.16, "glow_radius": 30.0,
		"carve": 0.0, "grain": 0.16, "dry_brush": 0.80, "char_burn": 0.0,
		"num_color": Color("#6B6355"), "sub_color": Color("#5A5448"),
		"ornament": "seal",
		"oil_color": Color("#7A4A12"), "oil_strength": 0.78,
		"frame_color": Color("#9A9078"),
	},
}

# ---- 逐章特效参数（★ 加一章只填这张表）----
const EFFECTS := {
	"none": {"glow_strength": null, "oil_reach": 0.0, "wet_glint": 0.0, "ripple": 0.0,
		"ripple_period": 2.5, "beads": 0},
	"oil": {"oil_reach": 0.55, "oil_strength": 0.92, "wet_glint": 0.45, "ripple": 0.85,
		"ripple_period": 2.5, "beads": 2, "oil_color": Color("#D98F29"),
		"glow_color": Color("#C9862E"), "glow_strength": 0.40},
}

var style_name := "stele"
var chapter: Dictionary = {
	"num": "第一章", "name": "油雨", "sub": "菌邻城下 · 断代纪事", "effect": "oil",
}

var _bg: ColorRect
var _holder: Control
var _vp: SubViewport
var _title_tex: TextureRect
var _mat: ShaderMaterial
var _bg_mat: ShaderMaterial
var _num: Label
var _sub: Label
var _hint: Label
var _orn: Control
var _beads: Array[Control] = []
var _t := 0.0


func setup(cfg: Dictionary) -> void:
	chapter = chapter.duplicate()
	for k in cfg.keys():
		chapter[k] = cfg[k]
	if is_inside_tree():
		_build()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	for c in get_children():
		c.queue_free()
	_beads.clear()
	_bg = ColorRect.new()
	_bg.size = Vector2(W, H)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg_mat = ShaderMaterial.new()
	_bg_mat.shader = load(SH_BG)
	var st: Dictionary = STYLES.get(style_name, STYLES["stele"])
	for k in (st["bg"] as Dictionary).keys():
		_bg_mat.set_shader_parameter(k, st["bg"][k])
	_bg.material = _bg_mat
	add_child(_bg)

	_build_frame(st)

	_num = _mk_label(str(chapter.get("num", "")), NUM_SIZE, st["num_color"], NUM_TRACKING, false)
	_num.size = Vector2(W, 36)
	_num.position = Vector2(0, NUM_Y)
	_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_num.modulate.a = 0.0
	add_child(_num)

	_orn = _build_ornament(str(st.get("ornament", "diamond")), st)
	_orn.position = Vector2(0, DIV_Y)
	add_child(_orn)

	_build_title(st)

	_sub = _mk_label(str(chapter.get("sub", "")), SUB_SIZE, st["sub_color"], SUB_TRACKING, false)
	_sub.size = Vector2(360, 26)
	_sub.position = Vector2(W - 360 - 74, H - 104)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sub.modulate.a = 0.0
	add_child(_sub)

	_hint = _mk_label("任意键继续", HINT_SIZE, st["sub_color"], 3, false)
	_hint.size = Vector2(200, 22)
	_hint.position = Vector2(W - 200 - 74, H - 76)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.modulate.a = 0.0
	add_child(_hint)

	apply(_t)


func _build_title(st: Dictionary) -> void:
	_holder = Control.new()
	_holder.size = TITLE_RECT.size
	_holder.position = TITLE_RECT.position
	_holder.pivot_offset = TITLE_RECT.size * 0.5
	_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_holder)

	_vp = SubViewport.new()
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.size = Vector2i(int(TITLE_RECT.size.x * SS), int(TITLE_RECT.size.y * SS))
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(_vp)

	var lab := Label.new()
	lab.text = str(chapter.get("name", ""))
	var fv := FontVariation.new()
	fv.base_font = load(FONT_PATH)
	fv.spacing_glyph = TRACKING
	fv.variation_embolden = 0.38          # 再加重一点（用户：要「加粗点」）
	lab.add_theme_font_override("font", fv)
	lab.add_theme_font_size_override("font_size", int(TITLE_SIZE * SS))
	lab.add_theme_color_override("font_color", Color(1, 0, 0, 1))
	lab.add_theme_color_override("font_outline_color", Color(0, 1, 0, 1))
	lab.add_theme_constant_override("outline_size", int(OUTLINE_PX * SS))
	lab.size = Vector2(_vp.size)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp.add_child(lab)

	_title_tex = TextureRect.new()
	# 顺序要紧：先 expand/stretch 再给 texture/size，否则 min_size 被纹理原尺寸顶住，size 改不下来
	_title_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_title_tex.texture = _vp.get_texture()
	_title_tex.size = TITLE_RECT.size
	_title_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = load(SH_TITLE)
	_title_tex.material = _mat
	_holder.add_child(_title_tex)

	var eff: Dictionary = EFFECTS.get(str(chapter.get("effect", "none")), EFFECTS["none"])
	var glow_strength: float = st["glow_strength"]
	if eff.get("glow_strength", null) != null:
		glow_strength = float(eff["glow_strength"])
	_mat.set_shader_parameter("fill_color", st["fill_color"])
	_mat.set_shader_parameter("outline_color", st["outline_color"])
	_mat.set_shader_parameter("glow_color", eff.get("glow_color", st["glow_color"]))
	_mat.set_shader_parameter("glow_strength", glow_strength)
	_mat.set_shader_parameter("glow_radius", st["glow_radius"])
	_mat.set_shader_parameter("carve", st["carve"])
	_mat.set_shader_parameter("grain", st["grain"])
	_mat.set_shader_parameter("dry_brush", st["dry_brush"])
	_mat.set_shader_parameter("char_burn", st["char_burn"])
	_mat.set_shader_parameter("px_scale", SS)
	# 油膜色/强度按风格覆盖：同一章「油雨」在石/木/纸上不该是同一块金色
	var has_oil := float(eff.get("oil_strength", 0.0)) > 0.0
	var oil_strength: float = float(st.get("oil_strength", 0.0)) if has_oil else 0.0
	_mat.set_shader_parameter("oil_strength", oil_strength)
	_mat.set_shader_parameter("oil_color", st.get("oil_color", eff.get("oil_color", Color("#D98F29"))))
	_mat.set_shader_parameter("ripple_period", float(eff.get("ripple_period", 2.5)))


## 内嵌细框 + 四角刻痕：让卡面不是「一张图 + 一行字」，但也不抢字
func _build_frame(st: Dictionary) -> void:
	var fc: Color = st.get("frame_color", Color("#2B3745"))
	var root := Control.new()
	root.size = Vector2(W, H)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var inset := 44.0
	var lw := 1.0
	var body := fc
	body.a = 0.55
	var segs := [
		[Vector2(inset, inset), Vector2(W - inset * 2.0, lw)],
		[Vector2(inset, H - inset), Vector2(W - inset * 2.0, lw)],
		[Vector2(inset, inset), Vector2(lw, H - inset * 2.0)],
		[Vector2(W - inset, inset), Vector2(lw, H - inset * 2.0)],
	]
	for s in segs:
		var r := ColorRect.new()
		r.color = body
		r.position = s[0]
		r.size = s[1]
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(r)
	# 四角刻痕（短粗一点，像凿出来的角标）：每个角都画「横 + 竖」两笔
	var tick := 18.0
	var tw := 2.5
	var lit := fc
	lit.a = 0.90
	var x0 := inset
	var y0 := inset
	var x1 := W - inset - tw
	var y1 := H - inset - tw
	var corner_rects := [
		[Vector2(x0, y0), Vector2(tick, tw)], [Vector2(x0, y0), Vector2(tw, tick)],
		[Vector2(x1 + tw - tick, y0), Vector2(tick, tw)], [Vector2(x1, y0), Vector2(tw, tick)],
		[Vector2(x0, y1), Vector2(tick, tw)], [Vector2(x0, y1 + tw - tick), Vector2(tw, tick)],
		[Vector2(x1 + tw - tick, y1), Vector2(tick, tw)], [Vector2(x1, y1 + tw - tick), Vector2(tw, tick)],
	]
	for c in corner_rects:
		var r := ColorRect.new()
		r.color = lit
		r.position = c[0]
		r.size = c[1]
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(r)
	root.modulate.a = 1.0
	add_child(root)


## 抖动/落款装饰：一线 + 中间的小徽记（碑刻=菱形凿痕 / 木牌=钉帽 / 墨书=朱印）
func _build_ornament(kind: String, st: Dictionary) -> Control:
	var root := Control.new()
	root.size = Vector2(W, 28)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var half := 46.0
	var line_w := 70.0
	var lit: Color = st["num_color"]
	lit.a = 0.42
	var left := ColorRect.new()
	left.color = lit
	left.size = Vector2(line_w, 1.0)
	left.position = Vector2(W * 0.5 - half - line_w, 13)
	root.add_child(left)
	var right := ColorRect.new()
	right.color = lit
	right.size = Vector2(line_w, 1.0)
	right.position = Vector2(W * 0.5 + half, 13)
	root.add_child(right)
	if kind == "seal":
		# 朱印：一枚小红方 + 白文
		var seal := ColorRect.new()
		seal.color = Color("#A8332A")
		seal.size = Vector2(30, 30)
		seal.position = Vector2(W * 0.5 - 15, -3)
		root.add_child(seal)
		var ch := str(chapter.get("name", "章")).substr(0, 1)
		var lab := _mk_label(ch, 19, Color("#F2E9D8"), 0, true)
		lab.size = Vector2(30, 30)
		lab.position = Vector2(W * 0.5 - 15, -3)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		root.add_child(lab)
	elif kind == "nail":
		var dot := _radial(14.0, Color(0.05, 0.02, 0.0, 0.85))
		dot.position = Vector2(W * 0.5 - 7, 6)
		root.add_child(dot)
		var hi := _radial(5.0, Color(1.0, 0.86, 0.6, 0.55))
		hi.position = Vector2(W * 0.5 - 4, 8)
		root.add_child(hi)
	else:
		var d := ColorRect.new()
		d.color = st["glow_color"]
		d.size = Vector2(7, 7)
		d.position = Vector2(W * 0.5 - 3.5, 10)
		d.rotation_degrees = 45.0
		d.pivot_offset = Vector2(3.5, 3.5)
		root.add_child(d)
	root.modulate.a = 0.0
	return root


func _radial(radius: float, color: Color) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([color, Color(color.r, color.g, color.b, color.a * 0.55),
		Color(color.r, color.g, color.b, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	var tr := TextureRect.new()
	# 顺序同标题层：先 expand/stretch 再 texture/size，否则尺寸被纹理原尺寸（64）顶住
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture = gt
	tr.size = Vector2(radius * 2, radius * 2)
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _mk_label(text: String, size_px: int, color: Color, spacing: int, bold: bool) -> Label:
	var fv := FontVariation.new()
	fv.base_font = load(FONT_PATH)
	fv.spacing_glyph = spacing
	if bold:
		fv.variation_embolden = 0.3
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_override("font", fv)
	lab.add_theme_font_size_override("font_size", size_px)
	lab.add_theme_color_override("font_color", color)
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return lab


# ============================ 时间求值 ============================

## t：从卡片出现起算的秒数。入场动效全部在这里，纯函数，可 seek（截图/录制都靠它）
func apply(t: float) -> void:
	_t = t
	if _mat == null:
		return
	var eff: Dictionary = EFFECTS.get(str(chapter.get("effect", "none")), EFFECTS["none"])
	_bg_mat.set_shader_parameter("time_s", t)
	_mat.set_shader_parameter("time_s", t)

	# 主字：0→0.5s 从 scale 1.04 缓入 + 纵向 18px 上浮
	var k := _ease_out_cubic(clampf(t / 0.5, 0.0, 1.0))
	_holder.scale = Vector2(lerpf(1.04, 1.0, k), lerpf(1.04, 1.0, k))
	_holder.position = TITLE_RECT.position + Vector2(0, lerpf(18.0, 0.0, k))

	# 笔锋横向扫过：0.10–0.50s 扫完
	var sw := clampf((t - 0.10) / 0.40, 0.0, 1.0)
	_mat.set_shader_parameter("sweep", _ease_out_cubic(sw))

	# 章号 / 细线：先出来打底
	_num.modulate.a = clampf(t / 0.22, 0.0, 1.0)
	_orn.modulate.a = clampf((t - 0.16) / 0.30, 0.0, 1.0)

	# 油膜下渗：0.35→1.40s 渗到「一半停住」，然后不再动
	if float(eff.get("oil_reach", 0.0)) > 0.0:
		var ok := _ease_out_cubic(clampf((t - 0.35) / 1.05, 0.0, 1.0))
		_mat.set_shader_parameter("oil_reach", float(eff["oil_reach"]) * ok)
		_mat.set_shader_parameter("wet_glint", float(eff.get("wet_glint", 0.0)) * clampf((t - 1.05) / 0.5, 0.0, 1.0))
		_mat.set_shader_parameter("ripple", float(eff.get("ripple", 0.0)) * clampf((t - 0.6) / 0.8, 0.0, 1.0))

	# 油珠：油膜停住那一刻挂上去，慢慢变长
	for i in _beads.size():
		var b := _beads[i]
		var bk := clampf((t - 1.25 - 0.12 * float(i)) / 0.45, 0.0, 1.0)
		b.modulate.a = _ease_out_cubic(bk)
		b.scale = Vector2(1.0, lerpf(0.35, 1.0, _ease_out_cubic(bk)))

	# 副标晚 0.25s 浮上
	var sk := clampf((t - 0.75) / 0.45, 0.0, 1.0)
	_sub.modulate.a = sk
	_sub.position.y = (H - 104) + lerpf(10.0, 0.0, _ease_out_cubic(sk))
	_hint.modulate.a = clampf((t - 1.1) / 0.4, 0.0, 1.0) * 0.75


func _ease_out_cubic(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


func bead_count() -> int:
	return _beads.size()


func bead_debug() -> String:
	var parts: Array[String] = []
	for b in _beads:
		var body := b.get_child(0) as Control
		parts.append("pos=%s size=%s body=%s/%s" % [
			str(b.position), str(b.size), str(body.position), str(body.size)])
	return " | ".join(parts)


## 渲染完成后调用：从字芯的底沿量出油珠挂点（不在代码里写死坐标，换章名也能挂对）
func place_beads() -> void:
	var n := int(EFFECTS.get(str(chapter.get("effect", "none")), EFFECTS["none"]).get("beads", 0))
	if n <= 0 or _vp == null:
		return
	var img := _vp.get_texture().get_image()
	if img == null:
		print("CC_BEAD img=null")
		return
	print("CC_BEAD vp=%s rect=%s" % [str(_vp.size), str(_title_tex.size)])
	var w := img.get_width()
	var h := img.get_height()
	# 逐列找字芯最底像素（-1 = 该列无字）
	var bottoms: Array[int] = []
	for x in range(0, w, 2):
		var y := h - 1
		var found := -1
		while y >= 0:
			if img.get_pixel(x, y).r > 0.5:
				found = y
				break
			y -= 1
		bottoms.append(found)
	# 先量字的水平范围（字是居中的，不能按整幅宽度均分，否则取样点落在空白里）
	var min_i := -1
	var max_i := -1
	for i in bottoms.size():
		if bottoms[i] > 0:
			if min_i < 0:
				min_i = i
			max_i = i
	if min_i < 0 or max_i <= min_i:
		print("CC_BEAD no_fill min=%d max=%d" % [min_i, max_i])
		return
	var span := max_i - min_i
	var picks: Array[int] = []
	for i in n:
		var seg := float(i + 0.5) / float(n)
		var cx := int(float(min_i) + seg * float(span))
		var radius := int(maxf(10.0, float(span) * 0.16 / float(n)))
		var best := -1
		var best_y := -1
		var best_run := -1
		for dx in range(-radius, radius + 1, 2):
			var idx: int = clampi(cx + dx, 0, bottoms.size() - 1)
			var by: int = bottoms[idx]
			if by <= 0:
				continue
			# 往上看这一列的笔画有多厚：油珠要挂在粗笔画的下沿，挂细笔上会像浮点
			var run := 0
			var yy: int = by
			while yy >= 0 and img.get_pixel(idx * 2, yy).r > 0.5:
				run += 1
				yy -= 1
			if run > best_run or (run == best_run and by > best_y):
				best_run = run
				best_y = by
				best = idx
		if best >= 0 and best_y > 0 and best_run >= 6:
			picks.append(best * 2)   # 回到像素列（取样步长 2）
			picks.append(best_y)
	print("CC_BEAD span=%d..%d picks=%s" % [min_i * 2, max_i * 2, str(picks)])
	if picks.size() < 2:
		return
	for i in n:
		var col: int = picks[i * 2]
		var row: int = picks[i * 2 + 1]
		var b := _make_bead()
		b.position = Vector2(float(col) / SS - 7.0, float(row) / SS - 10.0)
		b.pivot_offset = Vector2(7.0, 0.0)
		_holder.add_child(b)
		_beads.append(b)


func _make_bead() -> Control:
	# 一颗油珠 = 细颈 + 圆头（只一个圆会读成「光点」，读不成「挂着的油」）
	var root := Control.new()
	root.size = Vector2(14, 25)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var eff: Dictionary = EFFECTS.get(str(chapter.get("effect", "none")), EFFECTS["none"])
	var oc: Color = eff.get("oil_color", Color("#D98F29"))
	var base := Color(oc.r * 0.82, oc.g * 0.64, oc.b * 0.42, 0.98)
	var neck := _radial(5.0, base)
	neck.position = Vector2(3.6, -4.0)
	neck.size = Vector2(6.8, 17.0)
	root.add_child(neck)
	var head := _radial(7.0, base)
	head.position = Vector2(0.0, 8.0)
	head.size = Vector2(14.0, 15.0)
	root.add_child(head)
	var hi := _radial(2.2, Color(1.0, 0.95, 0.82, 0.92))
	hi.position = Vector2(3.6, 11.4)
	hi.size = Vector2(4.4, 4.4)
	root.add_child(hi)
	root.modulate.a = 0.0
	return root
