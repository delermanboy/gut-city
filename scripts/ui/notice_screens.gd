extends Control
##
## 顺序：片头 4.42s → 本场（适龄 1.8s → 忠告 2.2s）→ 标题。
##
## 合规要求的是「内容被展示」，不是「强制停留到某个时长」。所以：
##   · 每屏各自计时，展示满 `MIN_SHOW`（1.5s）后，任意键/点击立刻进下一屏；
##   · 1.5s 之前按键**完全不响应**，不缓冲、不排队（否则展示时间就是假的）；
##   · 跳过只缩短尾部，不跳过内容：适龄屏跳 → 仍进忠告屏，忠告屏同样要满 1.5s；
##   · 首次启动与后续启动**同一套逻辑**，不做「记住已看过」——少一条分支少一处 bug；
##   · 每屏右下角有「按任意键继续 ▸」小字提示，可解除的瞬间才浮现 + 轻微呼吸（减少动效时静态）。
## 两屏各 0.5s 淡入、0.4s 淡出；「减少动效」只把淡入淡出改直切，**不缩短停留**。
## 1.8s / 2.2s 是「整屏时长（含淡入淡出）」，这样冷启动总时长可控（门禁 ≤10.5s）。
##
## 埋点：`NOTICE_SCREEN <屏> show/hide`、`NOTICE_END_MS=<进程绝对毫秒>`（两屏都打完时打一次，门禁用）。
##
## 视觉约束（UI 设计系统）：纯黑底 #05080F、唯一主字、无圆角、无发光、无卡片阴影。
##
## 实拍：godot --path . res://scenes/Notice.tscn -- --notice-shots=0.9,1.82,2.9 --notice-out=res://docs/tech

const W := 1280.0
const H := 720.0
const OUT_W := 1920
const OUT_H := 1080
const BG := Color("#05080F")
const INK := Color("#EDEFF2")

# ---- 时间轴（秒，从 _ready 起算）----
const A_TOTAL := 1.80      # 适龄屏整屏时长
const A_FADE_IN := 0.50
const A_FADE_OUT := 0.40
const B_TOTAL := 2.20      # 忠告屏整屏时长
const B_FADE_IN := 0.50
const B_FADE_OUT := 0.40
const B_START := A_TOTAL   # 1.80
const TOTAL := A_TOTAL + B_TOTAL   # 4.00
## 每屏「必须被展示」的时长（秒）：满这个时长后才允许跳过，之前按键一律不响应
const MIN_SHOW := 1.50
## 「按任意键继续」提示：箭头不进文案（队规 11-01）。箭头以后要加就走出图，
## 现在这行本身就是一句完整的话，不靠符号也读得懂。
const HINT_TEXT := "按任意键继续"

# ---- 文案（标点与换行按规范原样）----
const AGE_SEAL := "12+"
const AGE_LINE1 := "本游戏适合 12 岁及以上用户"
const AGE_LINE2 := "本作为微生态科普作品，不含暴力、恐怖内容"
const NOTICE_TITLE := "健康游戏忠告"
const NOTICE_L1 := "抵制不良游戏，拒绝盗版游戏。注意自我保护，谨防受骗上当。"
const NOTICE_L2 := "适度游戏益脑，沉迷游戏伤身。合理安排时间，享受健康生活。"

var _root: Control
var _age: Control
var _notice: Control

var _t := 0.0
var _finished := false
var _live := false
var _skipping := false
var _hint_a: Label
var _hint_b: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shots := ""
	var out := "res://docs/tech"
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--notice-shots="):
			shots = arg.trim_prefix("--notice-shots=")
		elif arg.begins_with("--notice-out="):
			out = arg.trim_prefix("--notice-out=")
	if shots != "":
		_shot(shots, out)
	else:
		_go_live()


# ============================ 构建 ============================

func _go_live() -> void:
	_live = true
	_root = Control.new()
	_root.size = Vector2(W, H)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_build(_root)
	_age.visible = false
	_notice.visible = false
	resized.connect(_fit.bind(_root))
	_fit(_root)
	_pose(0.0)
	print("NOTICE_STATE start age=%.1f notice=%.1f total=%.1f" % [A_TOTAL, B_TOTAL, TOTAL])


func _fit(page: Control) -> void:
	var s: float = minf(size.x / W, size.y / H)
	page.scale = Vector2(s, s)
	page.position = Vector2((size.x - W * s) * 0.5, (size.y - H * s) * 0.5)


func _make_page(vp: SubViewport) -> Control:
	var page := Control.new()
	page.size = Vector2(W, H)
	page.scale = Vector2(OUT_W / W, OUT_H / H)
	vp.add_child(page)
	_build(page)
	return page


func _build(page: Control) -> void:
	var bg := ColorRect.new()
	bg.color = BG
	bg.size = Vector2(W, H)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(bg)

	# ---- 适龄屏 ----
	_age = Control.new()
	_age.name = "AgeGate"
	_age.size = Vector2(W, H)
	_age.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_age)

	var seal := Panel.new()
	seal.name = "AgeSeal"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = INK
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(0)     # 硬约束：不加圆角
	sb.shadow_size = 0              # 硬约束：不加发光/阴影
	seal.add_theme_stylebox_override("panel", sb)
	seal.size = Vector2(96, 96)
	seal.position = Vector2(640 - 48, 300 - 48)
	_age.add_child(seal)

	var seal_txt := _label(AGE_SEAL, 34, INK, 1, true)
	seal_txt.size = Vector2(96, 96)
	seal_txt.position = Vector2.ZERO
	seal_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	seal_txt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	seal.add_child(seal_txt)

	var l1 := _label(AGE_LINE1, 20, INK, 2)
	l1.size = Vector2(W, 32)
	l1.position = Vector2(0, 404)
	l1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l1.modulate.a = 0.86
	_age.add_child(l1)

	var l2 := _label(AGE_LINE2, 14, INK, 1)
	l2.size = Vector2(W, 24)
	l2.position = Vector2(0, 444)
	l2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l2.modulate.a = 0.55
	_age.add_child(l2)

	# 右下角继续提示（展示满 1.5s 才浮现，见 _arm_hint）
	_hint_a = _hint_label()
	_age.add_child(_hint_a)
	_hint_b = _hint_label()

	# ---- 忠告屏 ----
	_notice = Control.new()
	_notice.name = "HealthNotice"
	_notice.size = Vector2(W, H)
	_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
	page.add_child(_notice)

	var ttl := _label(NOTICE_TITLE, 18, INK, 6, true)
	ttl.size = Vector2(W, 30)
	ttl.position = Vector2(0, 300)
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_child(ttl)

	var n1 := _label(NOTICE_L1, 18, INK, 1)
	n1.size = Vector2(W, 32)
	n1.position = Vector2(0, 372)
	n1.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_child(n1)

	var n2 := _label(NOTICE_L2, 18, INK, 1)
	n2.size = Vector2(W, 32)
	n2.position = Vector2(0, 372 + 32)     # 行距 1.8 × 18 ≈ 32
	n2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_notice.add_child(n2)
	_notice.add_child(_hint_b)


## 右下角「按任意键继续 ▸」：小字、不抢主字；alpha 由 _arm_hint 控制
func _hint_label() -> Label:
	var lab := _label(HINT_TEXT, 13, INK, 2)
	lab.size = Vector2(320, 24)
	lab.position = Vector2(W - 320 - 40, H - 24 - 30)
	lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lab.modulate.a = 0.0
	return lab


# ============================ 时间求值 ============================

func _pose(t: float) -> void:
	_t = t
	_age.modulate.a = _screen_alpha(t, 0.0, A_TOTAL, A_FADE_IN, A_FADE_OUT)
	_notice.modulate.a = _screen_alpha(t, B_START, B_TOTAL, B_FADE_IN, B_FADE_OUT)
	# 不在场的屏真隐藏：测试按 is_visible_in_tree() 判断，不会把两屏的 Label 同时算作「可见」
	_track(_age, t >= 0.0 and t < A_TOTAL, "age")
	_track(_notice, t >= B_START and t < TOTAL, "notice")
	if _live:
		if t >= MIN_SHOW:
			_arm_hint(_hint_a)
		if t >= B_START + MIN_SHOW:
			_arm_hint(_hint_b)


var _shown_at := {}

func _track(screen: Control, on: bool, key: String) -> void:
	if screen.visible == on:
		return
	screen.visible = on
	if not _live:
		return
	var now := Time.get_ticks_msec()
	if on:
		_shown_at[key] = now
		print("NOTICE_SCREEN %s show t=%.2f" % [key, _t])
	elif _shown_at.has(key):
		print("NOTICE_SCREEN %s hide t=%.2f visible_ms=%d" % [key, _t, now - int(_shown_at[key])])


## 单屏 alpha：r = 减少动效（直切，但停留不变）
func _screen_alpha(t: float, start: float, total: float, fin: float, fout: float) -> float:
	var lt := t - start
	if lt < 0.0 or lt > total:
		return 0.0
	if GameState.is_reduce_motion():
		return 1.0 if lt < total - 0.001 else 0.0
	if lt < fin:
		return lt / fin
	if lt > total - fout:
		return clampf((total - lt) / fout, 0.0, 1.0)
	return 1.0


# ============================ 播放 ============================

func _process(delta: float) -> void:
	if not _live or _finished:
		return
	_t += delta
	_pose(_t)
	if _t >= TOTAL:
		_go_title()


# ============================ 跳过（每屏展示满 MIN_SHOW 之后） ============================

## 提示浮现 + 呼吸。减少动效时只给静态 0.75，不做呼吸。
func _arm_hint(lab: Label) -> void:
	if lab == null or bool(lab.get_meta("armed", false)):
		return
	lab.set_meta("armed", true)
	var tw := create_tween()
	if GameState.is_reduce_motion():
		tw.tween_property(lab, "modulate:a", 0.75, 0.25)
		return
	tw.tween_property(lab, "modulate:a", 0.78, 0.35)
	tw.set_loops()
	tw.tween_property(lab, "modulate:a", 0.45, 0.9)


## 当前这一屏已经展示了多久
func _screen_elapsed() -> float:
	return _t if _t < B_START else _t - B_START


## 允许跳过的条件：当前屏**游戏时间**和**真实墙钟**都满 MIN_SHOW。
## 两个都要：只用游戏时间，QA 按 `visible_ms`（墙钟）判就会差几十毫秒不达标；
## 只用墙钟，暂停时内容其实没在展示也会被放行。
func _can_skip() -> bool:
	if _finished or _skipping:
		return false
	if _screen_elapsed() < MIN_SHOW:
		return false
	var key := "age" if _t < B_START else "notice"
	if not _shown_at.has(key):
		return false
	var wall_ms := Time.get_ticks_msec() - int(_shown_at[key])
	return wall_ms >= int(MIN_SHOW * 1000.0)


## 按键/点击：满了就进下一屏，没满就完全忽略（不缓冲、不排队，展示时间必须是真的）
func _input(event: InputEvent) -> void:
	if not _live or _finished or _skipping:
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
	if not pressed:
		return
	print("NOTICE_SKIP_TRY t=%.2f screen_elapsed=%.2f allowed=%s"
		% [_t, _screen_elapsed(), str(_can_skip())])
	if not _can_skip():
		return
	get_viewport().set_input_as_handled()
	_skip_to_next()


## 跳过只缩短尾部：适龄屏 → 忠告屏（忠告屏同样要满 MIN_SHOW），忠告屏 → 标题
func _skip_to_next() -> void:
	_skipping = true
	# 先记住"现在在哪一屏"：淡出这 0.15s 里 _t 还在走，等淡完再判断会跨到下一屏去
	var on_age := _t < B_START
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.15)
	await tw.finished
	if on_age:
		_t = B_START
		_pose(_t)
		var tw2 := create_tween()
		tw2.tween_property(_root, "modulate:a", 1.0, 0.2)
		_skipping = false
	else:
		_go_title()


func _go_title() -> void:
	if _finished:
		return
	_finished = true
	print("NOTICE_STATE done elapsed=%.2f" % _t)
	# 门禁用：两屏都打完时打一次进程绝对毫秒，配 SPLASH_MS 算冷启动
	print("NOTICE_END_MS=%d" % Time.get_ticks_msec())
	SceneRouter.goto_title(0.2)


# ============================ 截图 ============================

func _shot(list: String, out_dir: String) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(OUT_W, OUT_H)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	_make_page(vp)
	for raw in list.split(","):
		var s := raw.strip_edges()
		if s == "":
			continue
		_pose(s.to_float())
		await get_tree().process_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := vp.get_texture().get_image()
		var path := "%s/notice-t%ss.png" % [out_dir, s.replace(".", "p")]
		var err := img.save_png(ProjectSettings.globalize_path(path))
		print("NOTICE_SHOT t=%s err=%d path=%s" % [s, err, path])
	get_tree().quit()


func _label(text: String, size_px: int, color: Color, spacing: int, bold: bool = false) -> Label:
	var base: Font = get_theme_font("font", "Label")
	if base == null:
		base = ThemeDB.fallback_font
	var fv := FontVariation.new()
	fv.base_font = base
	fv.spacing_glyph = spacing
	if bold:
		fv.variation_embolden = 0.5
	var lab := Label.new()
	lab.text = text
	lab.add_theme_font_override("font", fv)
	lab.add_theme_font_size_override("font_size", size_px)
	lab.add_theme_color_override("font_color", color)
	lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return lab
