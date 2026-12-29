class_name LogoIntro
extends Control
## 片头双 logo 出场（公众号「炎途有光」徽章 → 游戏「菌邻城下」毛笔标），可 seek，纯函数求值
##
##   · 公众号：`assets/branding/logo_yantu_clean_1024.png` —— 1024² RGBA，币缘 r=496 切干净；
##   · 游戏：`assets/video/derived/logo_title_alpha.png` —— 毛笔字标抠 alpha 版。
##
##   · 公众号是**金属徽章**，没有墨 → 压落（不是墨洇）：压感缩放 + 0.06s 下陷 + 椭圆接触阴影
##     + 币缘外扩的冲击环 + 45° 扫光 + 静置呼吸；
##   · 游戏是毛笔字 → 笔锋从左往右扫入，前沿有湿边，字内墨有厚薄，**不做整体缩放弹出**；
##   · 两段之间 0.38s 极暗换气，整段 ≤4s。
##
## 两套时间表（同一个类，改 profile）：
##   engine（引擎片头）：hit 0.18 → title_in 2.10 → 3.70s
##   promo （宣传片）  ：hit 0.00 → title_in 1.88 → 4.00s（公众号 0–1.5 / 极暗 0.38 / 游戏 1.9–4.0）
##   studio_out = title_in − 0.60、studio_gone = title_in − 0.38，两套都成立，所以只写一份推导。
##
## 用法：
##   var li := LogoIntro.new(); li.profile = "promo"; add_child(li); li.play()
##   li.apply(0.42)                                    # 逐帧 seek（抓帧/录制/剪辑对齐）

const W := 1920.0
const H := 1080.0

const TEX_STUDIO := "res://assets/branding/logo_yantu_clean_1024.png"
const TEX_TITLE := "res://assets/video/derived/logo_title_alpha.png"
const SH_STUDIO := "res://assets/shaders/logo_stamp.gdshader"
const SH_BRUSH := "res://assets/shaders/logo_brush.gdshader"

const BG_COLOR := Color("#05080F")      # 片头黑场（与过场黑场同源）

# ---- 两套时间表（只给 hit / title_in / 游戏段停留，其余推导）----
const PROFILES := {
	"engine": {"hit": 0.18, "title_in": 2.10, "title_hold": 1.60},   # → 3.70s
	"promo": {"hit": 0.00, "title_in": 1.88, "title_hold": 2.12},    # → 4.00s
	# splash 专用：只取徽章段。studio_out = title_in − 0.60 = 1.70 → 徽章到 1.70 仍**满亮静止**，
	"splash": {"hit": 0.18, "title_in": 2.30, "title_hold": 1.12},
}
const GAP := 0.38                        # 两段之间的极暗换气
const STUDIO_FADE := 0.22                # 公众号淡出用时

# ---- 压落 ----
const PRESS_SCALE := 1.10                # 起始缩放
const PRESS_DUR := 0.16                  # 1.10 → 1.00
const DIP_DUR := 0.06                    # 下陷 1.00 → 0.985 → 1.00
const DIP_AMT := 0.015
## 压落瞬间 alpha 0→1。**只给 1 帧**（30fps ≈0.033s）：再长就会出现「半透明的币」，
const POP_FADE := 0.035
# ---- 冲击环 ----
const RING_DELAY := 0.04
const RING_DUR := 0.28
const RING_FROM := 1.00                  # 半径倍数（币径）
const RING_TO := 1.55
const RING_ALPHA := 0.40
# ---- 接触阴影 ----
const SHADOW_AB := 0.55                  # 落定瞬间 alpha
const SHADOW_A_END := 0.18
const SHADOW_SCALE_FROM := 0.92          # 横向 = 0.92 × 币径
const SHADOW_SCALE_TO := 1.25
const SHADOW_DUR := 0.25
const SHADOW_SQUASH := 0.35              # 椭圆压扁（高度 = 宽度 × 0.35）
const SHADOW_DROP := 0.34                # 椭圆中心下移（× 币径）：要落在币下沿才看得见
const SWEEP_DELAY := 0.37                # 落定之后才开始扫
const SWEEP_DUR := 0.30                  # 0.3s 走完
const SWEEP_AMT := 0.40                  # 峰值亮度 +40%（旧值 0.18 看不出来）
const SWEEP_WIDTH := 0.11                # 带宽 ≈1/3 币径（高斯 σ，FWHM≈0.26 UV ≈ 币径 27%）
# ---- 静置增亮（单调，不是正弦呼吸）----
## 所以改成两段**单调台阶**：落定 → 扫光前 +0.02；扫光扫过之后台阶再抬到 +0.06 并一直保持。
## 这样「扫光」是唯一的一次性亮峰，扫完停在比之前**更高**的位置，不回落到原位。
const HOLD_GLOW := 0.02
const HOLD_GLOW_AFTER_SWEEP := 0.06
const GLOW_STEP_DUR := 0.15              # 扫光结束后抬到后平台用的时间
# ---- 版面（1920×1080 设计空间；S01 徽章居中、S02 字标居中）----
const STUDIO_PLATE := 660.0
const STUDIO_CY := 540.0                 # 画面正中（旧值 520 偏上 20px）
const TITLE_W := 1120.0
const TITLE_CY := 540.0                  # 画面正中

var profile := "engine"
## false = 只演公众号徽章段，不演游戏字标（splash 用：字标由 splash 自己的墨迹版负责，
## 两套字标叠在同一时刻会打架）。默认 true，宣传片/引擎片头录制不受影响。
@export var title_segment := true

var _root: Control
var _dust: Control
var _floor: TextureRect
var _shadow: TextureRect
var _studio: TextureRect
var _title: TextureRect
var _studio_mat: ShaderMaterial
var _brush_mat: ShaderMaterial
var _t := 0.0
var _playing := false

signal finished


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	resized.connect(_fit)
	_fit()
	apply(_t)


func _process(delta: float) -> void:
	if not _playing:
		return
	_t += delta
	if _t >= total_seconds():
		_t = total_seconds()
		_playing = false
		apply(_t)
		finished.emit()
		return
	apply(_t)


func play() -> void:
	_t = 0.0
	_playing = true
	apply(_t)


func stop() -> void:
	_playing = false


# ---- 时间表现算（不写死第二遍）----
func _hit() -> float:
	return float(PROFILES.get(profile, PROFILES["engine"])["hit"])


func _title_in() -> float:
	return float(PROFILES.get(profile, PROFILES["engine"])["title_in"])


func studio_out() -> float:
	return _title_in() - GAP - STUDIO_FADE


func studio_gone() -> float:
	return _title_in() - GAP


func total_seconds() -> float:
	return _title_in() + float(PROFILES.get(profile, PROFILES["engine"])["title_hold"])


## 给验收探针用：徽章在视口坐标里的全局矩形（逻辑像素）。别去读私有节点。
func badge_rect() -> Rect2:
	if _studio == null:
		return Rect2()
	return _studio.get_global_rect()


## 段落表：给抓帧工具和文档打印，不靠手算
func segments() -> Array:
	return [
		{"name": "黑场", "from": 0.0, "to": _hit()},
		{"name": "公众号 logo", "from": _hit(), "to": studio_gone()},
		{"name": "极暗（换气）", "from": studio_gone(), "to": _title_in()},
		{"name": "游戏 logo", "from": _title_in(), "to": total_seconds()},
	]


func _build() -> void:
	_root = Control.new()
	_root.size = Vector2(W, H)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = BG_COLOR
	bg.size = Vector2(W, H)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(bg)

	# 底噪：极淡的尘埃 + 雨丝，压在 logo 之下，不许盖过 logo（α ≤ 0.09）
	_dust = Control.new()
	_dust.size = Vector2(W, H)
	_dust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_dust)
	_dust.draw.connect(_draw_dust)

	# 币下面那层极淡的暖光：接触阴影要有东西可压，纯黑场上黑阴影是看不见的
	var d := STUDIO_PLATE
	var c := Vector2(W * 0.5, STUDIO_CY)
	_floor = _radial(Color(0.85, 0.70, 0.42, 0.14))
	_floor.size = Vector2(d * 1.55, d * 0.80)
	_floor.position = c - _floor.size * 0.5 + Vector2(0, d * 0.20)
	_root.add_child(_floor)

	# 接触阴影：椭圆，中心下移到币下沿之外（否则整块被不透明的币盖住，等于没做）
	_shadow = _radial(Color(0.0, 0.0, 0.0, 1.0))
	_shadow.size = Vector2(d * SHADOW_SCALE_FROM, d * SHADOW_SCALE_FROM * SHADOW_SQUASH)
	_shadow.position = c - _shadow.size * 0.5 + Vector2(0, d * SHADOW_DROP)
	_shadow.pivot_offset = _shadow.size * 0.5
	_shadow.modulate.a = 0.0
	_root.add_child(_shadow)

	# ---- 公众号 logo（金属徽章）----
	_studio = TextureRect.new()
	_studio.texture = load(TEX_STUDIO)
	_studio.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_studio.stretch_mode = TextureRect.STRETCH_SCALE
	_studio.size = Vector2(d, d)
	_studio.position = c - _studio.size * 0.5
	_studio.pivot_offset = Vector2(d, d) * 0.5
	_studio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_studio_mat = ShaderMaterial.new()
	_studio_mat.shader = load(SH_STUDIO)
	_studio.material = _studio_mat
	_root.add_child(_studio)

	# ---- 游戏 logo（毛笔字标）----
	_title = TextureRect.new()
	_title.texture = load(TEX_TITLE)
	_title.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title.stretch_mode = TextureRect.STRETCH_SCALE
	var tw := TITLE_W
	var th := TITLE_W * 476.0 / 1198.0
	_title.size = Vector2(tw, th)
	_title.position = Vector2(W * 0.5 - tw * 0.5, TITLE_CY - th * 0.5)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_brush_mat = ShaderMaterial.new()
	_brush_mat.shader = load(SH_BRUSH)
	_title.material = _brush_mat
	_root.add_child(_title)


func _radial(color: Color) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([color, Color(color.r, color.g, color.b, color.a * 0.55),
		Color(color.r, color.g, color.b, 0.0)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 128
	gt.height = 128
	var tr := TextureRect.new()
	# 顺序：先 expand/stretch 再 texture/size（否则 size 被纹理原尺寸顶住）
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.texture = gt
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _fit() -> void:
	if _root == null:
		return
	var s := minf(size.x / W, size.y / H)
	if s <= 0.0:
		s = 1.0
	_root.scale = Vector2(s, s)
	_root.position = (size - Vector2(W, H) * s) * 0.5


# ============================ 时间求值 ============================

## t：从片头开始起的秒数。纯函数，可任意 seek
func apply(t: float) -> void:
	_t = t
	if _studio == null:
		return
	var hit := _hit()
	var ht := t - hit

	# ---------- ① 公众号徽章：压落 ----------
	# 压感：1.10 → 1.00（0.16s），再 0.06s 轻微下陷回弹，像币压在桌面上
	var press := clampf(ht / PRESS_DUR, 0.0, 1.0)
	var sc := lerpf(PRESS_SCALE, 1.0, _ease_out_cubic(press))
	var dip_u := clampf((ht - PRESS_DUR) / DIP_DUR, 0.0, 1.0)
	if ht > PRESS_DUR and dip_u < 1.0:
		sc -= DIP_AMT * sin(PI * dip_u)
	_studio.scale = Vector2(sc, sc)
	# 压落瞬间才现身（0.07s），不做整段淡入
	var pop := clampf(ht / POP_FADE, 0.0, 1.0)
	var s_fade := 1.0 - clampf((t - studio_out()) / STUDIO_FADE, 0.0, 1.0)
	_studio_mat.set_shader_parameter("fade", clampf(pop * s_fade, 0.0, 1.0))

	# 冲击环：币缘 1.00 → 1.55 倍，0.28s，α 0.40 → 0
	# 衰减用 sqrt：线性衰减时环刚露出币缘就已经暗到看不见（实测第一版几乎不可见）
	var ru := clampf((ht - RING_DELAY) / RING_DUR, 0.0, 1.0)
	_studio_mat.set_shader_parameter("ring_k", lerpf(RING_FROM, RING_TO, _ease_out_cubic(ru)))
	_studio_mat.set_shader_parameter("ring_alpha", RING_ALPHA * pow(maxf(1.0 - ru, 0.0), 0.35))

	# 45° 扫光：落定之后从左上扫到右下，0.3s 走一遍
	var su := clampf((ht - SWEEP_DELAY) / SWEEP_DUR, 0.0, 1.0)
	_studio_mat.set_shader_parameter("sweep_pos", lerpf(-0.20, 1.20, _ease_in_out_cubic(su)))
	_studio_mat.set_shader_parameter("sweep_width", SWEEP_WIDTH)
	_studio_mat.set_shader_parameter("sweep_amt", SWEEP_AMT * sin(PI * su))

	# 静置增亮：**单调台阶**——落定后 0 → +0.02；扫光扫过再抬到 +0.06 并保持，不回落到原位
	var settle_at := PRESS_DUR + DIP_DUR
	var hold_span := maxf(studio_out() - hit - settle_at, 0.01)
	var hu := clampf((ht - settle_at) / hold_span, 0.0, 1.0)
	var after_sweep := clampf((ht - SWEEP_DELAY - SWEEP_DUR) / GLOW_STEP_DUR, 0.0, 1.0)
	var glow_level := lerpf(HOLD_GLOW, HOLD_GLOW_AFTER_SWEEP, after_sweep)
	_studio_mat.set_shader_parameter("hold_glow", glow_level * hu)

	# 接触阴影：落定瞬间最实，0.25s 内扩到 1.25× 并淡到 0.18
	var s_in := clampf(ht / 0.06, 0.0, 1.0)
	var se := clampf((ht - 0.06) / SHADOW_DUR, 0.0, 1.0)
	var sw: float = lerpf(SHADOW_SCALE_FROM, SHADOW_SCALE_TO, _ease_out_cubic(se))
	var k := sw / SHADOW_SCALE_FROM
	_shadow.scale = Vector2(k, k)
	_shadow.modulate.a = lerpf(SHADOW_AB, SHADOW_A_END, _ease_out_cubic(se)) * s_in * s_fade
	_floor.modulate.a = s_fade * s_in

	_studio.visible = t >= hit and t < studio_gone()

	# ---------- ② 游戏 logo：笔锋扫入 ----------
	var ti := _title_in()
	var sp := clampf((t - ti) / 0.62, 0.0, 1.0)
	_brush_mat.set_shader_parameter("sweep", _ease_in_out_cubic(sp))
	_title.visible = title_segment and t >= ti

	_dust.queue_redraw()


func _ease_out_cubic(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


func _ease_in_out_cubic(x: float) -> float:
	if x < 0.5:
		return 4.0 * x * x * x
	return 1.0 - pow(-2.0 * x + 2.0, 3.0) * 0.5


# ============================ 底噪 ============================

func _rnd(i: int) -> float:
	return fposmod(sin(float(i) * 12.9898) * 43758.5453, 1.0)


func _draw_dust() -> void:
	# 尘埃：低频慢漂，α 0.03–0.075。
	# 不加雨丝了：短斜线在 1080p 静帧上读起来像划痕，不是雨（第一版实拍结论）
	for i in 90:
		var r0 := _rnd(i * 3 + 1)
		var r1 := _rnd(i * 3 + 2)
		var r2 := _rnd(i * 3 + 3)
		var spd := 10.0 + r1 * 30.0
		var x := fposmod(r0 * W + _t * 5.0 * (0.4 + r2), W)
		var y := fposmod(r1 * H + _t * spd, H)
		var rad := 0.8 + r2 * 1.7
		var a := 0.030 + r0 * 0.045
		_dust.draw_circle(Vector2(x, y), rad, Color(0.83, 0.90, 1.0, a))
