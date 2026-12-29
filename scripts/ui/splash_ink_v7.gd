extends Control
## 启动演出 · 三拍版（v7）—— 独立文件，**不覆盖** scripts/ui/splash.gd（那份是 2.44s 两拍版）
##
## 为什么存在两份：2.44s 两拍版把「游戏字标」整拍砍掉了（为了过 ≤2.8s 的门禁）。
##
## 时间驱动、可 seek：所有元素状态 = f(t)，实拍帧 = 游戏内播放帧。
##
## 时间线（总长 4.42s）：
##   0.00–0.55  炎途有光徽章：从中心洇出成形（金属币不做墨点，scatter 已关）
##   0.55–1.20  （原「底部横笔」拍对金属币不成立，现为静置；待换成本 LogoIntro 的压落+扫光）
##   1.10–1.25  静置拍（原「右下 STUDIO 小字」随假 logo 一起作废，不再有 STUDIO 字样）
##   1.50–1.70  墨字自身 alpha 淡出（只淡标志，不淡背景）
##   1.70–2.75  印章浮出
##   2.00–2.45  金边扫光
##   2.80–3.10  印章淡到 0（**不留残影**，3.10 前彻底消失）
##   2.85–3.49  游戏字标「菌邻城下」四字洇开（每字 0.25s 内成形）
##   3.50–3.90  副标题淡入 + 上浮
##   4.20–4.40  整屏淡出 → 4.40 切标题页

const W := 1280.0
const H := 720.0
const OUT_W := 1920
const OUT_H := 1080

const BG := Color("#05080F")
const C_WARM := Color("#F3E4C2")
const C_SUB := Color("#8FA3B8")


const TEX_GZH := "res://assets/branding/logo_yantu_clean_1024.png"   # 印章拍：原用 logo_yantu.png，那张带白纸边，上屏有白圈
const TEX_INK := "res://assets/branding/title_logo_clean_v1.png"

const SH_BADGE := "res://assets/shaders/badge_key_sweep.gdshader"
const SH_INK := "res://assets/shaders/ink_reveal.gdshader"
## 片头之后接「适龄屏 → 忠告屏」，再由 Notice 自己进标题
const NEXT_SCENE := "res://scenes/Notice.tscn"

#   0–1.70  公众号徽章：压落 → 冲击环 → 45° 扫光 → 静置台阶增亮（交给 LogoIntro，逻辑不抄第二遍）
#   1.70    游戏字标起笔（墨迹版）→ 2.58 副标题 → 3.30 淡出 → 3.42 结束
const BADGE_END := 1.70          # 徽章段结束，也是字标起笔
const G_WORD := 1.70
const G_STAGGER := 0.13
const G_CHAR := 0.25
const G_WORD_END := 2.34
const H_SUB := 2.58
const H_SUB_END := 2.98
const I_HOLD := 2.58
const J_FADE := 3.30
const J_FADE_END := 3.42
const TOTAL := 3.42

# ---- 几何：只存「视口比例」，上屏坐标一律运行时算 ----
# 都会在别的窗口尺寸下飞出去。现在：
#   ① _layout() 先按视口算 k = min(vw/1280, vh/720)（等比 contain → 保证不出画）；
#   ② 每个元素的位置 = 视口中心 ± 比例 × 短边，尺寸 = 比例 × 短边；
#   ③ 没有任何一个上屏坐标是常量。设计值（420/344/1026/577/120/179/658）只作为比例来源，留在注释里备查。


const INK_W_REL := 1026.0 / W           # 字标节点宽 = 设计宽 80.2%（墨迹本体约 62%，节点含透明边）
const INK_H_REL := 577.0 / H
const INK_DROP_REL := 107.5 / H         # 字标中心在画面中心下方 14.9%（设计 467.5 vs 360）
## 字标 PNG 左右留白不对称：墨迹中心在节点宽度的 50.62% 处（离线量：1536 px 里亮像素 178..1376）。
## 不补这 0.62%，字标整体偏右 6.4 设计 px（真跑量出来 +9.5 物理 px）。
const INK_ART_DX := 0.0062
const SUB_DROP_REL := 314.0 / H         # 副标题中心在画面中心下方 43.6%（设计 674 vs 360）
const SUB_BOX_H := 32.0                 # 副标题行高（设计 px，随 k 缩放）

var _root: Control
var _bg: ColorRect
var _spores_far: SporesLayer
var _spores_near: SporesLayer
var _vignette: TextureRect

# ---- 布局状态（全部由 _layout 从视口算出，不手工赋值）----
var _pg: Control                          # 当前页（live = _root）
var _k: float = 1.0                       # 等比系数：设计 px → 视口逻辑 px
var _view: Vector2 = Vector2(W, H)
var _sub_y0: float = 0.0                  # 副标题基线（页面局部坐标，_layout 写）
var _h_a: float = 0.0                     # 副标题当前透明度（_pose 写，_layout 重排时复用）


var _logo: LogoIntro

var _ink: TextureRect
var _ink_mat: ShaderMaterial
var _sub: Label

var _t: float = 0.0
var _start_ms: int = -1          # 片头首帧 ticks（SPLASH_START_MS），SPLASH_MS = END − START
var _live: bool = false
var _finishing: bool = false
## 跳过中（**不能和 _finishing 共用一个标志**）：_skip() 若把 _finishing 置真，
## 紧接着调 _go_title() 会被它自己的 `if _finishing: return` 拦死 —— 页面已淡到 alpha 0，
## 交棒永不发生，表现就是「片头点一下 → 永久黑屏」。测试员 11-01 16:2x 探针实测复现。
var _skipping: bool = false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	print("SPLASH_STATE start total=%.2f" % TOTAL)
	_go_live()
	# 门禁起点：片头**首帧真的画出来**的时刻（不是 _ready 时刻）。
	# 和 SPLASH_END_MS 配对判差值，引擎启动时间就不算在里面了。
	await RenderingServer.frame_post_draw
	_start_ms = Time.get_ticks_msec()
	print("SPLASH_START_MS=%d" % _start_ms)


func _go_live() -> void:
	_live = true
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build(_root)
	resized.connect(_fit.bind(_root))
	_fit(_root)
	if GameState.is_reduce_motion():
		_static_flow()
	else:
		_pose(0.0)
	_arm_watchdog()


func _fit(page: Control) -> void:
	_layout(page, size)


## 唯一布局入口：直接拿「当前视口尺寸」算，不读任何写死的上屏坐标。
## live：view = 本控件尺寸（= 逻辑视口）；预览：view = SubViewport 尺寸。
func _layout(page: Control, view: Vector2) -> void:
	if page == null or _logo == null or view.x <= 0.0 or view.y <= 0.0:
		return
	_pg = page
	_view = view
	_k = maxf(minf(view.x / W, view.y / H), 0.0001)
	page.scale = Vector2(_k, _k)
	page.position = Vector2((view.x - W * _k) * 0.5, (view.y - H * _k) * 0.5)
	page.size = view / _k

	var short: float = H * _k               # 画面短边（等比 contain 下 = 设计高 × k）
	var cx: float = view.x * 0.5
	var cy: float = view.y * 0.5

	# 背景 / 暗角：铺满视口，非 16:9 时不留黑边（旧版只铺 1280×720，上下会露出引擎底色）
	_place(_bg, Vector2(cx, cy), view)
	_place(_vignette, Vector2(cx, cy), view)

	# 徽章段（LogoIntro）铺满整页，它内部按 1920×1080 设计空间自适应：
	_place(_logo, Vector2(cx, cy), view)

	# 字标：按短边等比，中心落在画面中心下方
	_place(_ink, Vector2(cx - INK_ART_DX * INK_W_REL * W * _k, cy + INK_DROP_REL * short), Vector2(INK_W_REL * W * _k, INK_H_REL * short))
	_ink.pivot_offset = _ink.size * 0.5

	# 副标题：宽度铺满视口（居中排版），行高随 k
	_place(_sub, Vector2(cx, cy + SUB_DROP_REL * short), Vector2(view.x, SUB_BOX_H * _k))
	_sub_y0 = _sub.position.y
	_sub.position.y = _sub_y0 + 6.0 * (1.0 - _h_a)      # 重排时保住当前浮起量，别跳一帧

	# 孢子铺满视口
	_spores_far.area = view / _k
	_spores_near.area = view / _k


## 屏幕坐标 → 页面局部坐标（页面按 k 缩放、居中放置）
func _place(node: Control, screen_center: Vector2, screen_size: Vector2) -> void:
	if node == null:
		return
	node.size = screen_size / _k
	node.position = (screen_center - screen_size * 0.5 - _pg.position) / _k


func _make_page(vp: SubViewport) -> Control:
	var page := Control.new()
	page.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp.add_child(page)
	_build(page)
	_layout(page, Vector2(vp.size))
	return page


func _build(page: Control) -> void:
	# 几何一律交给 _layout()：这里只建节点、定层级，不写任何尺寸/坐标
	_bg = ColorRect.new()
	_bg.color = BG
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_bg)

	# 0–1.70 徽章段：直接用引擎片头那套 LogoIntro（压落+冲击环+扫光+接触阴影），
	# typewriter 式的「墨洇」对金属币不成立，别再自己写一遍 f(t)。
	# title_segment=false：字标由本文件的墨迹版负责，两套字标不许同时上。
	_logo = LogoIntro.new()
	_logo.profile = "splash"
	_logo.title_segment = false
	page.add_child(_logo)
	_logo.set_anchors_preset(Control.PRESET_TOP_LEFT)

	_spores_far = SporesLayer.new()
	_spores_far.count = 22
	_spores_far.radius_min = 0.8
	_spores_far.radius_max = 1.3
	_spores_far.speed = 6.0
	_spores_far.alpha_min = 0.10
	_spores_far.alpha_max = 0.18
	_spores_far.drift_dir = Vector2(1.0, 0.3)
	_spores_far.rng_seed = 20261101
	page.add_child(_spores_far)

	_spores_near = SporesLayer.new()
	_spores_near.count = 14
	_spores_near.radius_min = 1.5
	_spores_near.radius_max = 2.5
	_spores_near.speed = 14.0
	_spores_near.alpha_min = 0.16
	_spores_near.alpha_max = 0.28
	_spores_near.drift_dir = Vector2(-1.0, 0.45)
	_spores_near.rng_seed = 20261102
	page.add_child(_spores_near)

	# 徽章节点已交给 _logo（LogoIntro），本文件不再自带 _studio。

	# 徽章只出现一次（洇出 → 静置 → 淡出），之后直接切字标。
	# 原 `_gzh_glow/_gzh_badge/_gzh_ring` 三个节点与 E_*/F_*/DIM_* 时间常量一并删除。

	# 游戏字标（干净版）
	_ink = TextureRect.new()
	_ink.texture = _load_tex(TEX_INK)
	_ink.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ink.stretch_mode = TextureRect.STRETCH_SCALE
	_ink_mat = ShaderMaterial.new()
	_ink_mat.shader = load(SH_INK)
	_ink_mat.set_shader_parameter("reveal", 0.0)
	_ink_mat.set_shader_parameter("feather_w", 0.20)
	_ink.material = _ink_mat
	page.add_child(_ink)

	_sub = _label("肠道微生态 · 剧情科普游戏", 20, C_SUB, 4)
	_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sub.modulate.a = 0.0
	page.add_child(_sub)

	_vignette = TextureRect.new()
	_vignette.texture = _radial(Vector2(256, 144), Color(0.0, 0.0, 0.0, 0.0), Color(0.0, 0.0, 0.0, 1.0), true)
	_vignette.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vignette.stretch_mode = TextureRect.STRETCH_SCALE
	_vignette.modulate.a = 0.20
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_vignette)


# ============================ 时间求值 ============================

func _pose(t: float) -> void:
	_t = t

	_spores_far.modulate.a = _seg(t, 0.0, 0.40, "out_sine")
	_spores_near.modulate.a = _seg(t, 0.05, 0.60, "out_sine")
	_spores_far.set_time(t)
	_spores_near.set_time(t)

	# 徽章段整段交给 LogoIntro（压落/冲击环/扫光/台阶增亮都在它里面，纯 f(t)，可任意 seek）
	if _logo != null:
		_logo.apply(t)

	# 游戏字标：逐字 0.25s 内成形
	var reveal := 0.0
	for i in 4:
		var t0: float = G_WORD + float(i) * G_STAGGER
		reveal += _seg(t, t0, t0 + G_CHAR, "in_out_sine")
	_ink_mat.set_shader_parameter("reveal", reveal)

	var h_a := _seg(t, H_SUB, H_SUB_END, "out_sine")
	_h_a = h_a
	_sub.modulate.a = h_a
	_sub.position.y = _sub_y0 + 6.0 * (1.0 - h_a)   # 起手低 6 设计 px，向上浮到位（随 k 缩放）

	var breath_v := 0.0
	if t > I_HOLD:
		breath_v = 0.5 - 0.5 * cos(TAU * (t - I_HOLD) / 2.2)
	_vignette.modulate.a = 0.20 + 0.03 * breath_v

	_set_page_alpha(1.0 - _seg(t, J_FADE, J_FADE_END, "in_sine"))


func _set_page_alpha(a: float) -> void:
	var p := _page()
	if p != null:
		p.modulate.a = clampf(a, 0.0, 1.0)


func _page() -> Control:
	if _live:
		return _root
	if get_child_count() > 0:
		var vp := get_child(0)
		if vp is SubViewport and vp.get_child_count() > 0:
			return vp.get_child(0) as Control
	return null


func _static_flow() -> void:
	_pose(1.40)
	await get_tree().create_timer(0.60).timeout
	_pose(2.40)
	await get_tree().create_timer(0.40).timeout
	_pose(3.30)
	await get_tree().create_timer(0.60).timeout
	_go_title()


func _process(delta: float) -> void:
	if not _live or _finishing or _skipping:
		return
	if GameState.is_reduce_motion():
		return
	_t = minf(_t + delta, TOTAL)
	_pose(_t)
	if _t >= J_FADE_END:
		_go_title()


func _input(event: InputEvent) -> void:
	if not _live or _finishing or _skipping:
		return
	var pressed := false
	if event is InputEventKey:
		pressed = event.pressed and not event.echo
	elif event is InputEventMouseButton:
		pressed = event.pressed
	elif event is InputEventScreenTouch:
		pressed = event.pressed
	elif event is InputEventJoypadButton:
		pressed = event.pressed
	if pressed:
		_skip()


func _skip() -> void:
	if _finishing or _skipping:
		return
	_skipping = true
	if _t >= 0.12:
		_pose(TOTAL - 0.06)
		await get_tree().create_timer(0.10).timeout
	var p := _page()
	if p != null:
		var tw := create_tween()
		tw.tween_property(p, "modulate:a", 0.0, 0.18)
		await tw.finished
	_go_title()


func _go_title() -> void:
	if _finishing:
		return
	_finishing = true
	print("SPLASH_STATE done elapsed=%.2f" % _t)
	#   SPLASH_START_MS = 片头首帧的进程 ticks
	#   SPLASH_END_MS   = 交棒前最后一帧的进程 ticks
	#   SPLASH_MS       = **时长**（整数毫秒，= END − START），人读的那个
	# 门禁按 END − START 判 ≤ 5000；SPLASH_MS 是冗余值，两者对不上就判红。
	var end_ms := Time.get_ticks_msec()
	var dur_ms: int = end_ms - _start_ms
	if _start_ms < 0:
		push_warning("SPLASH_START_MS 未打出，时长不可信")
	print("SPLASH_END_MS=%d" % end_ms)
	print("SPLASH_MS=%d" % dur_ms)
	SceneRouter.goto_scene(NEXT_SCENE, 0.15)


## 看门狗：TOTAL + 1.5s 内没交棒就强制交棒。
## 片头是玩家看到的第一屏，任何一条分支漏调 _go_title()（比如上次的 _skip 死锁）都会变成
## 「永久黑屏 + 进程还活着」，比崩溃更难查。opening.gd 有同类看门狗，这里补上。
func _arm_watchdog() -> void:
	await get_tree().create_timer(TOTAL + 1.5).timeout
	if not is_inside_tree() or _finishing:
		return
	push_warning("片头看门狗触发：%.2fs 未交棒，强制进下一场景" % (TOTAL + 1.5))
	_go_title()


# ============================ 工具 ============================

func _seg(t: float, t0: float, t1: float, mode: String) -> float:
	if t1 <= t0:
		return 1.0 if t >= t1 else 0.0
	var x := clampf((t - t0) / (t1 - t0), 0.0, 1.0)
	match mode:
		"out_sine":
			return sin(x * PI * 0.5)
		"in_sine":
			return 1.0 - cos(x * PI * 0.5)
		"in_out_sine":
			return -(cos(PI * x) - 1.0) * 0.5
		"out_cubic":
			return 1.0 - pow(1.0 - x, 3.0)
		"in_cubic":
			return x * x * x
		"out_quad":
			return 1.0 - (1.0 - x) * (1.0 - x)
		_:
			return x


func _load_tex(path: String) -> Texture2D:
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	push_warning("缺素材：%s" % path)
	return null


func _radial(px: Vector2, inner: Color, outer: Color, inverted: bool = false) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, outer)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0 if not inverted else 0.5, 0.5)
	tex.width = int(px.x)
	tex.height = int(px.y)
	return tex


func _label(text: String, font_size: int, color: Color, spacing: int) -> Label:
	var base: Font = get_theme_font("font", "Label")
	if base == null:
		base = ThemeDB.fallback_font
	var fv := FontVariation.new()
	fv.base_font = base
	fv.spacing_glyph = spacing
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_override("font", fv)
	lab.add_theme_font_size_override("font_size", font_size)
	lab.add_theme_color_override("font_color", color)
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return lab

