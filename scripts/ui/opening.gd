extends Control
## 开场动画（冷启动第一幕）：黑场 → 序章图淡入 → 缓慢推近 → 字幕卡 → 淡出 → 标题。
##   0.0–0.15 全黑 / 0.15–0.95 序章图淡入（α 0→1，scale 1.06→1.00）/
##   0.95–1.00 镜头静止（scale 停在 1.00）/ 1.00–5.25 连续缓推（scale 1.00→1.05，**绕画面中心**）+ 底部琥珀光晕 + 尘埃 /
##   2.85–3.35 压暗到位 / 3.10–3.45 字幕带压暗带先到位 / 3.40–4.00 字幕逐字浮出（单字 0.34s、8px 上浮）/
##   5.35–6.15 淡出到黑 / 6.15 进第一章。
## 跳过：任意键/点击 → 0.3s 淡出直接进标题；「减少动效」→ 静态 1.2s 后直接进标题。
## 只播一次：GameState.flags["opening_shown"]（Splash 据此决定进开场还是直接进标题）；
##   设置页「重看开场」是显式重播入口，不看这个旗标。
## 字幕卡字体走 @export card_font（见下），美术标题字体定稿后只改这一处。
## 截图模式（QA）：godot --path <项目> res://scenes/Opening.tscn -- --opening-shot=<目录>
##   到 SHOT_BEATS 各拍一张 1920×1080 PNG 后退出；不给目录则落 res://docs/tech/opening。

const BG_PATH := "res://assets/art/bg/prologue_night_silhouette_v3.png"
const CARD_TEXT := "第一章 · 油雨"
const SKIP_HINT_TEXT := "任意键跳过"

# ---- 时间轴（秒，全部从本场景 _ready 起算）----
## 卡片落在下三分之一，不与人物剪影抢位置；尾巴静止压到 1.2s 内。
const T_BLACK := 0.15       # 0.0–0.15 全黑（Chief 11-01 定案：黑场压到 0.15s；测试侧断言已改成语义「≤0.3s」）
const T_FADE_IN := 0.95     # 0.15–0.95 淡入（保持 0.8s）+ 1.06→1.00
## 镜头静止段结束时刻：淡入到 1.00 后先停一下再推（契约 P0「0–1.0s 保持 1.00 不动」）
const T_HOLD_PUSH := 1.00
const T_PUSH := 2.85        # 压暗/提示退场的起点（整条时间轴随黑场前移 0.15）
const PUSH_END := 5.25      # 推镜走完的时刻
const DIM_RAMP := 0.5       # 压暗用时：2.85→3.35（3.35 前必须到位）
const CARD_START := 3.40    # 字幕卡淡入起点（压暗一到位就起字，不留空档）
const CARD_IN := 0.6        # 字幕卡淡入用时 → 4.3 全亮
const CARD_HOLD := 1.2      # 全亮后静止 1.2s
const T_CARD := CARD_START + CARD_IN            # 4.3 卡片全亮
const T_HOLD_END := T_CARD + CARD_HOLD          # 5.5 开始淡出
const T_FADE_OUT := 0.8     # 5.5→6.3 淡出到黑
const T_OUT := T_HOLD_END + T_FADE_OUT          # = 6.00 进第一章（4.00 全亮 + 1.2 静止 + 0.8 淡出；原注释 6.15 是错的）
const SKIP_FADE := 0.3      # 跳过时的淡出时长
const STATIC_SECONDS := 1.5 # 减少动效：静态停留 1.5s 直接进第一章（口径 ≤2.5s）
const WATCHDOG_SECONDS := 20.0

# ---- 视觉参数 ----
const SCALE_START := 1.06
## 曾经是 1.08——1.08 会把末帧和下一屏底图拉开 8%，交棒时看得见一跳。
const SCALE_END := 1.05
const DIM_MAX := 0.66
const SCRIM_MAX := 0.72        # 字幕带压暗：让字永远落在暗带上，不管底下是人物还是窗光
const CHAR_RISE := 8.0         # 逐字上浮距离（设计空间 px）
const CHAR_FADE := 0.34        # 单字淡入用时
const DUST_COUNT := 46
# 雨痕高光层：脚本里装，不进 tscn（它只是这一章的亮度引导，不是场景结构）
const RAIN_SHADER := preload("res://scripts/fx/rain_streaks.gdshader")
const CARD_FONT_SIZE := 34
const CARD_TRACKING := 12.0    # 字距（逐字排版，Regular 字重也读出「细」）
const CARD_DOT_GAP := 18.0     # 「·」两侧额外留白
const HINT_ALPHA := 0.5
const VIEW := Vector2(1280, 720)

# ---- 字体接口（等美术标题字体定稿后改这里，不硬编码字体路径）----
## 字幕卡字体：留空 = 跟随项目主题的默认字体（当前 Noto Sans SC）
@export var card_font: Font = null
## 字幕卡字号（1280×720 设计空间）
@export var card_font_size: int = CARD_FONT_SIZE

# ---- 截图模式 ----
const SHOT_BEATS: Array[float] = [0.1, 0.95, 2.3, 3.35, 4.05, 5.3]
const DEFAULT_SHOT_DIR := "res://docs/tech/opening"

@onready var bg: TextureRect = $Bg
@onready var glow: TextureRect = $Glow
@onready var dust: Control = $Dust
@onready var dim: ColorRect = $Dim
@onready var card: Control = $Card
@onready var skip_hint: Label = $SkipHint
@onready var card_center: CenterContainer = $Card/Center

var _card_row: HBoxContainer
var _card_chars: Array[Label] = []     # 逐字淡入用（包装节点的子 Label）
var _scrim: TextureRect
var _tweens: Array[Tween] = []
var _elapsed := 0.0
var _reduced := false
var _finished := false
var _start_ms: int = -1          # 实测总长用的起点（_ready 时刻）
var _skipping := false
var _shot_mode := false
var _shot_dir := ""
var _no_center_pivot := false
var _no_rain := false
# 拍点覆盖：--opening-beats=3.40,3.90
# ⚠ 只保证**单拍**用法（--opening-beats=5.30）。多拍连拍不可靠：实测七拍跑到第 6 拍时
#   _capture 里 await RenderingServer.frame_post_draw 不再返回，进程挂死（16:46 那一轮复现）。
#   要出多拍就一拍一次进程，脚本里循环调用即可。
var _shot_beats: Array = []
# 雨痕高光层（脚本文里建，不进 tscn：tscn 归开场场景结构，这一层是可选装的效果）
var rain: TextureRect


func _ready() -> void:
	_start_ms = Time.get_ticks_msec()
	_parse_cli()
	_reduced = GameState.is_reduce_motion()
	# 按存档槽记下「看过开场」：同一档再开新游戏不再播；继续读档本来就不播
	GameState.mark_opening_seen()
	GameState.flags["opening_shown"] = true  # 兼容旧断言
	_build_card()
	_build_scrim()
	_build_rain()
	_build_dust()
	_reset_layers()
	# 推镜必须绕画面中心缩放：Bg 是满屏 TextureRect，pivot 默认在左上角，
	# 不改这里的话 scale 是「从左上角放大」——画面会一路往左上漂，不是推近（动效师 11-01 修）。
	_center_bg()
	resized.connect(_center_bg)
	_fit_card_chars()
	set_process(not _reduced)
	# 启动埋点：开场是这个进程里第一块「内容是游戏」的可见屏，标题首帧前就打点（每进程只打一次）
	if DisplayServer.get_name() != "headless":
		GameState.report_startup_visible(Time.get_ticks_msec(), 0, "opening_visible")
	AudioManager.play_opening_cue("start")
	if _shot_dir != "":
		_shot_mode = true
		_run_animation(false)
		_run_shot_mode()
		return
	if _reduced:
		_run_static()
	else:
		_run_animation(true)
		_start_watchdog()


## 推镜以画面中心为缩放中心；Bg 是满屏 TextureRect，位置恒 0、pivot 收到正中
func _center_bg() -> void:
	if bg == null:
		return
	if _no_center_pivot:
		return
	bg.position = Vector2.ZERO
	bg.pivot_offset = bg.size * 0.5


# ---------- 时间轴 ----------

## end_to_title=false 时只演不放（截图模式自己收尾）
func _run_animation(end_to_title: bool) -> void:
	# 序章图：淡入（0.6–1.4），同时 1.06→1.00；随后 1.00→1.10 缓慢推近（1.4–6.0）
	var tw_fade := _track()
	tw_fade.tween_interval(T_BLACK)
	tw_fade.tween_property(bg, "modulate:a", 1.0, T_FADE_IN - T_BLACK)

	var tw_scale := _track()
	tw_scale.tween_interval(T_BLACK)
	tw_scale.tween_property(bg, "scale", Vector2.ONE, T_FADE_IN - T_BLACK) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	# 静止段：1.00 停到 T_HOLD_PUSH（契约 P0：0–1.0s 镜头不动）
	if T_HOLD_PUSH > T_FADE_IN:
		tw_scale.tween_interval(T_HOLD_PUSH - T_FADE_IN)
	# 连续缓推：T_HOLD_PUSH → PUSH_END 一直缓推，字是「在推的过程中浮出」，不是推完再上字
	tw_scale.tween_property(bg, "scale", Vector2(SCALE_END, SCALE_END), PUSH_END - T_HOLD_PUSH) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# 雨痕高光：随淡入一起起，1.2s 到位（补第二处亮度引导，不动黑色区）
	if rain != null:
		var tw_rain := _track()
		tw_rain.tween_interval(T_FADE_IN)
		tw_rain.tween_property(rain, "modulate:a", 1.0, 1.2)

	# 尘埃：推近开始后 0.2s 渐显
	var tw_dust := _track()
	tw_dust.tween_interval(T_FADE_IN + 0.2)
	tw_dust.tween_property(dust, "modulate:a", 1.0, 1.6)

	# 底部琥珀光晕：推近中段渐显，4.0s 满
	var tw_glow := _track()
	tw_glow.tween_interval(T_FADE_IN + 0.4)
	tw_glow.tween_property(glow, "modulate:a", 1.0, 2.4)

	# 跳过高：开场淡入后出现，压暗前退场
	var tw_hint := _track()
	tw_hint.tween_interval(T_FADE_IN)
	tw_hint.tween_property(skip_hint, "modulate:a", HINT_ALPHA, 0.5)
	tw_hint.tween_interval(T_PUSH - 0.6 - (T_FADE_IN + 0.5))
	tw_hint.tween_property(skip_hint, "modulate:a", 0.0, 0.6)

	# 画面：3.0–3.5 压暗到位 → 静止到 5.5 → 6.3 淡出到全黑
	var tw_dim := _track()
	tw_dim.tween_interval(T_PUSH)
	tw_dim.tween_property(dim, "color:a", DIM_MAX, DIM_RAMP) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tw_dim.tween_interval(T_HOLD_END - (T_PUSH + DIM_RAMP))
	tw_dim.tween_property(dim, "color:a", 1.0, T_FADE_OUT) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# 字幕卡：3.7 起淡入 0.6s（压暗已到位，字永远落在暗底上）
	var tw_card := _track()
	tw_card.tween_interval(CARD_START)
	tw_card.tween_property(card, "modulate:a", 1.0, CARD_IN) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# 字幕带压暗：先于字到位（3.25–3.60），保证第一个字浮出时底下已经是暗带
	var tw_scrim := _track()
	tw_scrim.tween_interval(CARD_START - 0.30)
	tw_scrim.tween_property(_scrim, "modulate:a", 1.0, 0.35) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# 逐字浮出：单字 0.34s 淡入 + 8px 上浮，字间隔 0.052s，最后一字正好在 4.15 落定
	_stagger_chars(CARD_IN, CHAR_FADE)

	_cue_at("card_in", CARD_START)

	if end_to_title:
		var tw_end := _track()
		tw_end.tween_interval(T_OUT)
		tw_end.tween_callback(func():
			# 实测总长（墙钟）：从 _ready 到交棒起点。设计值 T_OUT 与实测同时打，对不上就是时间轴被改坏了
			if _start_ms >= 0:
				print("OPENING_TOTAL_MS=%d" % (Time.get_ticks_msec() - _start_ms))
				print("OPENING_TOTAL_S=%.2f design=%.2f" % [
					float(Time.get_ticks_msec() - _start_ms) / 1000.0, T_OUT])
			_finish(0.15))


## 「减少动效」：静态停 1.5s 后直接进标题（不做推近/尘埃/字幕卡）
func _run_static() -> void:
	_show_static_frame()
	var tw := create_tween()
	tw.tween_interval(STATIC_SECONDS)
	tw.tween_callback(func(): _finish(0.05))


## 静态帧：序章图直接满屏（1.0 倍、不推近），无尘埃、无字幕卡
func _show_static_frame() -> void:
	bg.modulate.a = 1.0
	bg.scale = Vector2.ONE
	glow.modulate.a = 1.0
	if rain != null:
		rain.visible = false
	dust.visible = false
	card.visible = false
	skip_hint.visible = false
	if _scrim != null:
		_scrim.visible = false


# ---------- 收尾 ----------

func _finish(duration: float) -> void:
	if _finished:
		return
	_finished = true
	_kill_tweens()
	set_process(false)
	AudioManager.play_opening_cue("end")
	# 落点：新游戏 → 第一章；重看 → 回标题
	if GameState.opening_target == "story":
		SceneRouter.goto_story(duration)
	else:
		SceneRouter.goto_title(duration)


func _skip() -> void:
	if _finished or _skipping or _shot_mode:
		return
	_skipping = true
	_kill_tweens()
	set_process(false)
	# 这条 tween 不进 _tweens：它的回调要调 _finish，_finish 会 kill 全部 track
	var tw := create_tween()
	tw.tween_property(dim, "color:a", 1.0, SKIP_FADE)
	tw.tween_callback(func(): _finish(0.2))


func _start_watchdog() -> void:
	await get_tree().create_timer(WATCHDOG_SECONDS).timeout
	if not is_inside_tree() or _finished:
		return
	push_warning("开场动画看门狗触发：%.0fs 未结束，强制进标题" % WATCHDOG_SECONDS)
	_finish(0.2)


# ---------- 输入 ----------

func _unhandled_input(event: InputEvent) -> void:
	if _finished or _shot_mode:
		return
	if event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		_skip()
	elif event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		_skip()
	elif event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		_skip()


# ---------- 层构建 ----------

## 字幕卡：逐字排版拿字距（项目只有 Regular/Bold 两档字重，靠字距+暖白读出「细」）
func _build_card() -> void:
	_card_chars.clear()
	_card_row = HBoxContainer.new()
	_card_row.name = "CardRow"
	_card_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_card_row.add_theme_constant_override("separation", int(CARD_TRACKING))
	_card_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_center.add_child(_card_row)
	for ch in CARD_TEXT:
		if ch == " ":
			continue
		if ch == "·":
			_card_row.add_child(_card_spacer(CARD_DOT_GAP))
			_card_row.add_child(_card_char(ch))
			_card_row.add_child(_card_spacer(CARD_DOT_GAP))
		else:
			_card_row.add_child(_card_char(ch))


func _card_char(ch: String) -> Control:
	var label := Label.new()
	label.text = ch
	label.add_theme_font_size_override("font_size", card_font_size)
	# 字体接口：美术标题字体定稿后，把资源拖到 Opening 的 card_font 即可全套换掉
	if card_font != null:
		label.add_theme_font_override("font", card_font)
	label.add_theme_color_override("font_color", Color("#C9B99B") if ch == "·" else Color("#EFE6D2"))
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 逐字浮出的初始态：透明 + 落下 CHAR_RISE（HBox 排的是包装节点，字在包装里自由上浮）
	label.modulate.a = 0.0
	label.position = Vector2(0.0, CHAR_RISE)
	var wrap := Control.new()
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.add_child(label)
	_card_chars.append(label)
	return wrap


## 包装节点在入树后才有字体度量：这里统一定尺寸（否则 HBox 会把整行排塌）
func _fit_card_chars() -> void:
	for child in _card_row.get_children():
		if child is Label or child is Control and (child as Control).get_child_count() == 0:
			continue
		var label := (child as Control).get_child(0) as Label
		if label == null:
			continue
		var m := label.get_combined_minimum_size()
		label.size = m
		(child as Control).custom_minimum_size = Vector2(m.x, m.y)


## 字幕带压暗：底部渐变压暗，字永远落在暗带上（不是卡片、不是面板，是渐变带）
func _build_scrim() -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, SCRIM_MAX)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 8
	tex.height = 256
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	_scrim = TextureRect.new()
	_scrim.name = "Scrim"
	_scrim.texture = tex
	_scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scrim.stretch_mode = TextureRect.STRETCH_SCALE
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scrim.modulate.a = 0.0
	_scrim.anchor_left = 0.0
	_scrim.anchor_right = 1.0
	_scrim.anchor_top = 0.52
	_scrim.anchor_bottom = 1.0
	add_child(_scrim)
	move_child(_scrim, card.get_index())   # 压暗在图上、字在下


## 逐字浮出：单字 CHAR_FADE 秒淡入 + 上浮到位，整行在 total 秒内落定
func _stagger_chars(total: float, dur: float) -> void:
	var n := _card_chars.size()
	if n == 0:
		return
	var step := 0.0
	if n > 1:
		step = maxf((total - dur) / float(n - 1), 0.0)
	for i in n:
		var label := _card_chars[i]
		var tw := _track()
		tw.tween_interval(CARD_START + step * float(i))
		tw.tween_property(label, "modulate:a", 1.0, dur) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(label, "position:y", 0.0, dur) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _card_spacer(width: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(width, 1)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


## 窗玻璃雨痕高光：用屏幕亮度做遮罩，只在已经有光的玻璃上出，纯黑区一律不出
func _build_rain() -> void:
	if _no_rain:
		return
	rain = TextureRect.new()
	rain.name = "RainStreaks"
	rain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var mat := ShaderMaterial.new()
	mat.shader = RAIN_SHADER
	rain.material = mat
	add_child(rain)
	move_child(rain, glow.get_index() + 1)   # 压在底图和光晕之上、尘埃与压暗之下
	rain.modulate.a = 0.0


## 尘埃粒子：暖白小点在画面里上飘 + 横向微摆，确定种子（截图可复现）
func _build_dust() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261101
	for i in DUST_COUNT:
		var mote := ColorRect.new()
		mote.name = "Mote%d" % i
		mote.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var side := rng.randf_range(1.5, 3.2)
		mote.size = Vector2(side, side)
		mote.color = Color(1.0, 0.87, 0.64, rng.randf_range(0.10, 0.30))
		mote.position = Vector2(rng.randf_range(0.0, VIEW.x), rng.randf_range(120.0, VIEW.y - 20.0))
		mote.set_meta("speed", Vector2(rng.randf_range(5.0, 16.0), rng.randf_range(-15.0, -5.0)))
		mote.set_meta("phase", rng.randf() * TAU)
		dust.add_child(mote)


## 起始帧：全黑，只有黑场可见
func _reset_layers() -> void:
	bg.modulate.a = 0.0
	bg.scale = Vector2(SCALE_START, SCALE_START)
	glow.modulate.a = 0.0
	if rain != null:
		rain.modulate.a = 0.0
	dust.modulate.a = 0.0
	card.modulate.a = 0.0
	skip_hint.modulate.a = 0.0
	dim.color.a = 0.0
	if _scrim != null:
		_scrim.modulate.a = 0.0
	for label in _card_chars:
		label.modulate.a = 0.0
		label.position.y = CHAR_RISE


func _process(delta: float) -> void:
	_elapsed += delta
	for child in dust.get_children():
		var mote := child as Control
		if mote == null:
			continue
		var speed: Vector2 = mote.get_meta("speed")
		var phase: float = mote.get_meta("phase")
		mote.position += Vector2(speed.x + sin(_elapsed * 0.6 + phase) * 6.0, speed.y) * delta
		if mote.position.y < -8.0:
			mote.position.y = VIEW.y + 4.0
		if mote.position.x > VIEW.x + 4.0:
			mote.position.x = -4.0


# ---------- 辅助 ----------

func _track() -> Tween:
	var tw := create_tween()
	_tweens.append(tw)
	return tw


func _kill_tweens() -> void:
	for tw in _tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_tweens.clear()


## 音频接口：只报事件名，音源/播放由 AudioManager.play_opening_cue 决定（本版留空）
func _cue_at(event_name: String, seconds: float) -> void:
	var tw := _track()
	tw.tween_interval(seconds)
	tw.tween_callback(func(): AudioManager.play_opening_cue(event_name))


## 字幕卡纯文字（去掉排版留白），自检/QA 用
func card_text() -> String:
	var out := ""
	if _card_row == null:
		return out
	for child in _card_row.get_children():
		var label := child as Label
		if label == null and child is Control and (child as Control).get_child_count() > 0:
			label = (child as Control).get_child(0) as Label
		if label != null:
			out += label.text
	return out


func _parse_cli() -> void:
	var args: Array = []
	args.append_array(OS.get_cmdline_user_args())
	args.append_array(OS.get_cmdline_args())
	for raw in args:
		var arg := str(raw)
		if arg.begins_with("--opening-no-pivot"):
			# 仅用于 A/B 校验「推镜是否绕中心」：故意退回旧的左上角 pivot
			_no_center_pivot = true
		if arg.begins_with("--opening-no-rain"):
			# 仅用于 A/B 校验「雨痕高光只落在有光的玻璃上」：整层不装
			_no_rain = true
		if arg.begins_with("--opening-beats="):
			var beats_raw := arg.substr("--opening-beats=".length())
			_shot_beats.clear()
			for piece in beats_raw.split(",", false):
				_shot_beats.append(float(piece.strip_edges()))
		if not arg.begins_with("--opening-shot"):
			continue
		var value := arg.substr("--opening-shot".length())
		if value.begins_with("="):
			value = value.substr(1)
		value = value.strip_edges().trim_prefix("\"").trim_suffix("\"")
		_shot_dir = DEFAULT_SHOT_DIR if value == "" else value
	if _shot_dir == "":
		return
	if _shot_dir.begins_with("res://") or _shot_dir.begins_with("user://"):
		_shot_dir = ProjectSettings.globalize_path(_shot_dir)
	elif not _shot_dir.is_absolute_path():
		_shot_dir = ProjectSettings.globalize_path("res://").path_join(_shot_dir)


# ---------- 截图模式（QA） ----------

func _run_shot_mode() -> void:
	if DisplayServer.get_name() == "headless":
		# headless 截不了图；退一步验证「跳过 → 0.3s 淡出 → 标题」这条真链路，
		# 跑法：godot --headless --quit-after 240 --path <项目> res://scenes/Opening.tscn -- --opening-shot
		# 输出里出现 STARTUP_MS=... MARK=title_visible 即证明已进标题。
		print("OPENING_SHOT headless=1 -> 走跳过链路验证（看是否打出 MARK=title_visible）")
		_shot_mode = false   # 放行跳过（_skip 在截图模式下是不响应的）
		_skip()
		return
	var start := Time.get_ticks_msec()
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	# 用「相邻拍间隔」+ SceneTreeTimer 排队，而不是拿墙钟算进度：
	# 存 1920×1080 PNG 会阻塞主线程，墙钟会漂、tween 不会，用墙钟会让后面的拍全落后。
	var beats: Array = SHOT_BEATS if _shot_beats.is_empty() else _shot_beats
	var previous := 0.0
	for beat in beats:
		var beat_f := float(beat)
		var delay: float = beat_f - previous
		previous = beat_f
		if delay > 0.0:
			await get_tree().create_timer(delay).timeout
		await _capture(beat_f)
	print("OPENING_SHOT DONE beats=%d dir=%s wall_ms=%d" % [
		beats.size(), _shot_dir, Time.get_ticks_msec() - start,
	])
	get_tree().quit(0)


func _capture(beat: float) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	var path := _shot_dir.path_join("opening-t%04d.png" % int(round(beat * 100.0)))
	var err := image.save_png(path)
	var row := _card_row
	var chars_on := 0
	for label in _card_chars:
		if label.modulate.a > 0.99:
			chars_on += 1
	print("OPENING_STATE beat=%.2f card_a=%.2f dim_a=%.2f hint_a=%.2f bg_scale=%.3f scrim_a=%.2f chars=%d/%d dust=%d row=%s" % [
		beat, card.modulate.a, dim.color.a, skip_hint.modulate.a, bg.scale.x,
		_scrim.modulate.a if _scrim != null else 0.0, chars_on, _card_chars.size(),
		dust.get_child_count() if dust != null else -1,
		str(row.get_global_rect()) if row != null else "null",
	])
	print("OPENING_SHOT beat=%.2f size=%dx%d path=%s err=%d" % [
		beat, image.get_width(), image.get_height(), path, err,
	])
