class_name BtnSkin
extends RefCounted
##
## 用法：BtnSkin.apply($SomeButton, "primary")   # primary / secondary / slim
##
## 贴图只有 normal/hover/pressed 三态；另外两态在这里补：
##   focus    = hover 贴图 + 2px 暖色内描边（四根细条；这是真正的可见差异，不靠 modulate）
##   disabled = normal 贴图 + 整体压暗 0.55，0.1s 轮询跟随（按钮常常是“之后才变灰”的）
## 点击反馈三通道：视觉（贴图切换，引擎自带）+ 动效（0.97 缩放 + 文字下沉 2px，走 content_margin）
## + 音效（按下即响）。动效遵守「减少动效」开关：开了就瞬间切换，不缩放不位移。
##
##   ① 九宫格四边独立取值：三种形态的边框厚度差很大（凹槽左右 44/上下 40，纤维条左右 70/上下 10），
##      一个数字走天下会把厚边拉糊、把毛须抹平。
##   ② disabled 不能只在 apply() 时读一次——挂 0.1s 轮询。
##   ③ 不许开 clip_text：长文案（「采样 · 揭开暗牌 · 少出一张」）被裁成省略号，等于把代价说明吞掉。
##   ④ 容器里的按钮不用 position.y 做下沉（容器重排会覆盖）——改成 pressed 态的 content_margin 变化。

const DIR := "res://assets/art/ui/buttons/"

## 四边九宫格 margin 按形态分开取；pad_* 是文字可落区（板中央凹槽）的内边距
const SKINS := {
	"primary": {
		"ml": 24, "mr": 24, "mt": 24, "mb": 24,
		"pad_x": 40, "pad_y": 26, "font": 28, "min_h": 88.0,
	},
	"secondary": {
		"ml": 44, "mr": 44, "mt": 40, "mb": 40,
		"pad_x": 36, "pad_y": 18, "font": 22, "min_h": 62.0,
	},
	"slim": {
		"ml": 70, "mr": 70, "mt": 10, "mb": 10,
		"pad_x": 22, "pad_y": 10, "font": 17, "min_h": 40.0,
	},
}

const FOCUS_RING := Color(1.0, 0.78, 0.42, 0.92)   # 暖色内描边，不发光
const RING_W := 2
const FOCUS_MODULATE := Color(1.06, 1.02, 0.94)     # 只做轻微色温偏移，可见性交给描边

## 按下动效规格（动效师定，写进 docs/art/动效方案.md §16）
const PRESS_SCALE := 0.97
const PRESS_DROP := 2.0
const PRESS_MS := 110
const RELEASE_MS := 90
const PRESS_MIN_MS := 90
const PRESS_MAX_MS := 120
const DISABLED_POLL := 0.1


static func apply(btn: Button, tier: String = "primary") -> void:
	if btn == null or not SKINS.has(tier):
		return
	var cfg: Dictionary = SKINS[tier]
	btn.set_meta("btn_tier", tier)
	btn.add_theme_stylebox_override("normal", _box(tier, "normal", cfg, 0.0))
	btn.add_theme_stylebox_override("hover", _box(tier, "hover", cfg, 0.0))
	btn.add_theme_stylebox_override("pressed", _box(tier, "pressed", cfg, PRESS_DROP))
	# focus 用 hover 贴图 + 暖色偏移；真正肉眼可见的是那圈 2px 描边
	var focus_box := _box(tier, "hover", cfg, 0.0)
	focus_box.modulate_color = FOCUS_MODULATE
	btn.add_theme_stylebox_override("focus", focus_box)
	btn.add_theme_stylebox_override("disabled", _box(tier, "normal", cfg, 0.0))

	btn.add_theme_font_size_override("font_size", int(cfg["font"]))
	btn.add_theme_color_override("font_color", Color("#F2E7CF"))
	btn.add_theme_color_override("font_hover_color", Color("#FFF6E2"))
	btn.add_theme_color_override("font_pressed_color", Color("#E4D2AE"))
	btn.add_theme_color_override("font_focus_color", Color("#FFF6E2"))
	btn.add_theme_color_override("font_disabled_color", Color(0.82, 0.80, 0.74, 0.55))
	btn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	btn.add_theme_constant_override("outline_size", 2)
	# ③ 不裁字：文字放不下就撑开按钮，宁可变宽也不能把代价说明吃掉
	btn.clip_text = false
	btn.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	btn.autowrap_mode = TextServer.AUTOWRAP_OFF
	btn.custom_minimum_size.y = maxf(btn.custom_minimum_size.y, float(cfg["min_h"]))

	if _find_focus_ring(btn) == null:
		_build_focus_ring(btn)
	_set_ring_visible(btn, false)

	if not btn.has_meta("btn_skin_wired"):
		btn.set_meta("btn_skin_wired", true)
		btn.focus_entered.connect(func() -> void:
			_set_ring_visible(btn, true)
			AudioManager.play_sfx("hover"))
		btn.focus_exited.connect(func() -> void: _set_ring_visible(btn, false))
		btn.button_down.connect(func() -> void: _press_down(btn))
		btn.button_up.connect(func() -> void: _press_up(btn))
		btn.mouse_exited.connect(func() -> void: _release_visual(btn))
		# ② disabled 是运行期才变的：0.1s 轮询跟随，变了才动
		var poll := Timer.new()
		poll.name = "__SkinPoll"
		poll.wait_time = DISABLED_POLL
		poll.autostart = true
		poll.one_shot = false
		btn.add_child(poll)
		poll.timeout.connect(func() -> void: _sync_disabled(btn))
	_sync_disabled(btn)


static func _box(tier: String, state: String, cfg: Dictionary, drop_px: float) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	var path := DIR + "btn_%s_%s.png" % [tier, state]
	if ResourceLoader.exists(path):
		sb.texture = load(path)
	sb.texture_margin_left = float(cfg["ml"])
	sb.texture_margin_right = float(cfg["mr"])
	sb.texture_margin_top = float(cfg["mt"])
	sb.texture_margin_bottom = float(cfg["mb"])
	sb.content_margin_left = float(cfg["pad_x"])
	sb.content_margin_right = float(cfg["pad_x"])
	# ④ 下沉不用 position：只把「文字可落区」整体下移，板子与热区都不动。
	# 方向要认准：content_rect 上边 = 框上边 + margin_top，所以「上边距 +drop、下边距 -drop」
	# 才是整体下移 drop；反过来写会变成上移。总高不变（+drop 与 -drop 抵消）。
	sb.content_margin_top = float(cfg["pad_y"]) + drop_px
	sb.content_margin_bottom = float(cfg["pad_y"]) - drop_px
	return sb


## 竖牌（世界里的物件，如剧情页右缘「菌志」）：美术没给这套贴图，五态用代码画，
## 但语汇和木牌一致——focus 是左缘 2px 暖色刻线 + 底色亮一档（不是描一圈发光），
## pressed 反向压暗，disabled 整块退灰。把这套从调用方搬进来，是为了「五态只有一份实现」，
## 而不是每个屏各写一遍再逐个走样。
static func apply_plaque(btn: Button, accent: Color = Color("#C9862E"), font_size: int = 16) -> void:
	if btn == null:
		return
	btn.set_meta("btn_tier", "plaque")
	btn.add_theme_stylebox_override("normal", _plaque_box(accent, 0.55, 1, 1.0, Vector4(0, 0, 0, 0)))
	btn.add_theme_stylebox_override("hover", _plaque_box(accent, 0.70, 1, 1.10, Vector4(0, 0, 0, 0)))
	btn.add_theme_stylebox_override("focus", _plaque_box(accent, 0.78, 2, 1.22, Vector4(2, 0, 0, 0)))
	btn.add_theme_stylebox_override("pressed", _plaque_box(accent, 0.88, 1, 0.72, Vector4(0, 0, 0, 0)))
	btn.add_theme_stylebox_override("disabled", _plaque_box(accent, 0.30, 1, 1.0, Vector4(0, 0, 0, 0)))

	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", accent)
	btn.add_theme_color_override("font_hover_color", accent.lightened(0.22))
	btn.add_theme_color_override("font_focus_color", Color(0.95, 0.72, 0.30, 0.95))
	btn.add_theme_color_override("font_pressed_color", accent.darkened(0.15))
	btn.add_theme_color_override("font_disabled_color", Color(accent.r, accent.g, accent.b, 0.35))

	if _find_focus_ring(btn) == null:
		_build_focus_ring(btn)
	_set_ring_visible(btn, false)
	if not btn.has_meta("btn_skin_wired"):
		btn.set_meta("btn_skin_wired", true)
		btn.focus_entered.connect(func() -> void:
			_set_ring_visible(btn, true)
			AudioManager.play_sfx("hover"))
		btn.focus_exited.connect(func() -> void: _set_ring_visible(btn, false))
		btn.button_down.connect(func() -> void: AudioManager.play_sfx("confirm"))
		btn.mouse_exited.connect(func() -> void: _release_visual(btn))


## bg_alpha / border_w / bright 三档一起走，保证五态之间是「同一块牌子换了光」，不是五种牌子
static func _plaque_box(accent: Color, bg_alpha: float, border_w: int, bright: float,
		extra_border: Vector4) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06 * bright, 0.05 * bright, 0.03 * bright, bg_alpha)
	sb.border_color = Color(accent.r, accent.g, accent.b, accent.a)
	sb.set_border_width_all(border_w)
	sb.border_width_left = maxi(int(extra_border.x), border_w)
	sb.set_corner_radius_all(0)
	return sb


## 美术已经给了 normal/hover/pressed 三态贴图的按钮（三桥的石栏拉杆 / 菌牌 / 蜡印 / 石栏）：
## **不换贴图**——美术那套已经是这个世界的东西，套木牌九宫格才是毁画面。
## 这里补的是美术没画的那两态：focus 的 2px 暖色描边环、disabled 的整体压暗，
## 外加「按下即响」的确认音。五态从三种变五种，靠的是补，不是替换。
static func apply_over_art(btn: Button) -> void:
	if btn == null:
		return
	btn.set_meta("btn_tier", "art")
	if _find_focus_ring(btn) == null:
		_build_focus_ring(btn)
	_set_ring_visible(btn, false)
	if not btn.has_meta("btn_skin_wired"):
		btn.set_meta("btn_skin_wired", true)
		btn.focus_entered.connect(func() -> void:
			_set_ring_visible(btn, true)
			AudioManager.play_sfx("hover"))
		btn.focus_exited.connect(func() -> void: _set_ring_visible(btn, false))
		btn.button_down.connect(func() -> void: AudioManager.play_sfx("confirm"))
		var poll := Timer.new()
		poll.name = "__SkinPoll"
		poll.wait_time = DISABLED_POLL
		poll.autostart = true
		poll.one_shot = false
		btn.add_child(poll)
		poll.timeout.connect(func() -> void: _sync_disabled(btn))
	_sync_disabled(btn)


## 文字 CTA（第二档皮肤）：压在插画/演出画面上、或者本身就是排版的一部分，
## 贴木牌九宫格会把画面毁掉。但五态一个不少——这一档只是把「板」换成「底线 + 字色」，
## 不是「不接皮肤」。meta 同样写 btn_tier，覆盖率门禁认它，不靠豁免凑绿。
##
## 用法：BtnSkin.apply_text($Ending/NextChapterBtn)   # 有益绿
##       BtnSkin.apply_text($Chronicle/Cta, Color("#4EC9E8"))
static func apply_text(btn: Button, accent: Color = Color("#B8E62E"), font_size: int = 20) -> void:
	if btn == null:
		return
	btn.set_meta("btn_tier", "text")
	btn.add_theme_stylebox_override("normal", _text_box(accent, 1, Color(0, 0, 0, 0), 0.0, 0.42))
	btn.add_theme_stylebox_override("hover", _text_box(accent, 2, Color(1, 1, 1, 0.05), 0.0, 0.85))
	btn.add_theme_stylebox_override("pressed", _text_box(accent, 2, Color(0, 0, 0, 0.12), PRESS_DROP, 0.95))
	# focus 与 hover 的差别放在「底线加粗 + 描边不透明」上，不靠 modulate：
	# StyleBoxFlat 没有 modulate_color（那是 StyleBoxTexture 的属性），
	# 之前那行每调一次就报一次 Invalid assignment，结局屏章节卡首当其冲。
	# 真正肉眼可见的差异仍由 __FocusRing 那圈 2px 暖色描边承担。
	var focus_box := _text_box(accent, 2, Color(1, 1, 1, 0.06), 0.0, 1.0)
	btn.add_theme_stylebox_override("focus", focus_box)
	btn.add_theme_stylebox_override("disabled", _text_box(accent, 1, Color(0, 0, 0, 0), 0.0, 0.18))

	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color(accent.r, accent.g, accent.b, 0.86))
	btn.add_theme_color_override("font_hover_color", accent.lightened(0.25))
	btn.add_theme_color_override("font_pressed_color", accent.darkened(0.12))
	btn.add_theme_color_override("font_focus_color", accent.lightened(0.25))
	btn.add_theme_color_override("font_disabled_color", Color(accent.r, accent.g, accent.b, 0.30))
	btn.clip_text = false

	if _find_focus_ring(btn) == null:
		_build_focus_ring(btn)
	_set_ring_visible(btn, false)
	if not btn.has_meta("btn_skin_wired"):
		btn.set_meta("btn_skin_wired", true)
		btn.focus_entered.connect(func() -> void:
			_set_ring_visible(btn, true)
			AudioManager.play_sfx("hover"))
		btn.focus_exited.connect(func() -> void: _set_ring_visible(btn, false))
		btn.button_down.connect(func() -> void: AudioManager.play_sfx("confirm"))
		btn.mouse_exited.connect(func() -> void: _release_visual(btn))


static func _text_box(accent: Color, underline: int, bg: Color, drop_px: float, alpha: float) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_width_bottom = underline
	sb.border_color = Color(accent.r, accent.g, accent.b, alpha)
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 10.0
	sb.content_margin_right = 10.0
	sb.content_margin_top = 10.0 + drop_px
	sb.content_margin_bottom = 10.0 - drop_px
	return sb


## 求某档「按下态相对常态」文字下移了多少 px（探针/测试共用，避免各自心算再算错）
static func text_drop_px(tier: String) -> float:
	if not SKINS.has(tier):
		return 0.0
	var cfg: Dictionary = SKINS[tier]
	var n := _box(tier, "normal", cfg, 0.0)
	var p := _box(tier, "pressed", cfg, PRESS_DROP)
	var dt := p.content_margin_top - n.content_margin_top
	var db := p.content_margin_bottom - n.content_margin_bottom
	return (dt - db) * 0.5   # 上边下移 dt、下边下移 db，重心移动量取两者均值


## disabled：按钮自身 modulate 压暗 + 关掉点击反馈的动效
static func _sync_disabled(btn: Button) -> void:
	if not is_instance_valid(btn):
		return
	var want := Color(0.55, 0.55, 0.55, 1.0) if btn.disabled else Color(1, 1, 1, 1)
	if btn.modulate != want:
		btn.modulate = want
	if btn.disabled:
		_release_visual(btn)


## focus 描边：四根 2px 细条，跟随按钮矩形；不做发光、不加圆角
static func _build_focus_ring(btn: Button) -> Control:
	var ring := Control.new()
	ring.name = "__FocusRing"
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ring.offset_left = 5
	ring.offset_top = 5
	ring.offset_right = -5
	ring.offset_bottom = -5
	for side in ["top", "bottom", "left", "right"]:
		var bar := ColorRect.new()
		bar.name = "bar_" + str(side)
		bar.color = FOCUS_RING
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		match str(side):
			"top":
				bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
				bar.offset_bottom = RING_W
			"bottom":
				bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
				bar.offset_top = -RING_W
			"left":
				bar.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
				bar.offset_right = RING_W
			"right":
				bar.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
				bar.offset_left = -RING_W
		ring.add_child(bar)
	btn.add_child(ring)
	return ring


static func _find_focus_ring(btn: Button) -> Control:
	return btn.get_node_or_null("__FocusRing") as Control


static func _set_ring_visible(btn: Button, on: bool) -> void:
	var ring := _find_focus_ring(btn)
	if ring != null:
		ring.visible = on


## 按下：先响再动（不等松手）。只做缩放，位移由 pressed 态 stylebox 的 content_margin 负责，
## 这样按钮在 VBox/HBox 里也不会被容器重排吃掉或错位。
static func _press_down(btn: Button) -> void:
	# 木槌两拍（落 → 稳），不是通用点击声：按下这一下要听得出「算数了」
	AudioManager.play_sfx("confirm")
	_kill_tween(btn)
	btn.set_meta("__skin_base_scale", btn.scale)
	btn.pivot_offset = btn.size * 0.5
	if GameState.is_reduce_motion():
		btn.scale = Vector2.ONE
		return
	var tw := btn.create_tween()
	btn.set_meta("__skin_tw", tw)
	tw.tween_property(btn, "scale", Vector2(PRESS_SCALE, PRESS_SCALE), PRESS_MS / 1000.0) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)


static func _press_up(btn: Button) -> void:
	_kill_tween(btn)
	if GameState.is_reduce_motion():
		btn.scale = Vector2.ONE
		btn.remove_meta("__skin_base_scale")
		return
	var tw := btn.create_tween()
	btn.set_meta("__skin_tw", tw)
	tw.tween_property(btn, "scale", Vector2.ONE, RELEASE_MS / 1000.0) \
		.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_callback(func() -> void:
		btn.scale = Vector2.ONE
		btn.remove_meta("__skin_base_scale"))


static func _release_visual(btn: Button) -> void:
	_kill_tween(btn)
	btn.scale = Vector2.ONE
	btn.remove_meta("__skin_base_scale")


static func _kill_tween(btn: Button) -> void:
	if btn.has_meta("__skin_tw"):
		var t: Variant = btn.get_meta("__skin_tw")
		if t is Tween and (t as Tween).is_valid():
			(t as Tween).kill()
		btn.remove_meta("__skin_tw")


## 把按钮恢复到静止态（中途切「减少动效」、按住时按钮被隐藏/切屏都靠它兜底）
static func _reset_press(btn: Button) -> void:
	_release_visual(btn)


## 给测试用的规格读数（探针直接断言，不靠目测）
static func spec() -> Dictionary:
	return {
		"scale": PRESS_SCALE, "drop": PRESS_DROP,
		"press_ms": PRESS_MS, "release_ms": RELEASE_MS,
		"window_min_ms": PRESS_MIN_MS, "window_max_ms": PRESS_MAX_MS,
		"margins": {
			"primary": [SKINS["primary"]["ml"], SKINS["primary"]["mt"]],
			"secondary": [SKINS["secondary"]["ml"], SKINS["secondary"]["mt"]],
			"slim": [SKINS["slim"]["ml"], SKINS["slim"]["mt"]],
		},
		"clip_text": false,
		"disabled_poll": DISABLED_POLL,
	}


## 按文案估算某档需要的最小宽度（供测试与调用方算尺寸；不含字体度量的近似值）
static func min_width_for(text: String, tier: String) -> float:
	if not SKINS.has(tier):
		return 0.0
	var cfg: Dictionary = SKINS[tier]
	var per_char := float(cfg["font"]) * 1.05
	return float(cfg["ml"] + cfg["mr"]) + float(cfg["pad_x"]) * 2.0 + per_char * float(text.length())
