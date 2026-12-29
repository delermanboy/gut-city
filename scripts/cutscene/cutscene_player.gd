class_name CutScenePlayer
extends CanvasLayer
## 游戏内过场演出基类（契约：docs/tech/video/资产清单-游戏内视频插入点-v1.md §1）
##
## 九条过场 = 一个通用基类 + 参数；五个结局额外共用 cut_scene_ending.gd（靠 ending_id 分支）。
## 底图与天象**不自己写 shader**：
##   · 底图 → ArtBackdrop.show_texture(instant=true)（instant：不淡入、不启内部 Ken Burns，
##     镜头归过场自己管，否则双重运动且首帧对不上原画）；
##   · 天象 → WeatherLayer.set_mode()（油雨是「慢、黏、拉丝」那套，不是宣传片 promo_rain）；
##   · Fx 只有可选的 promo_film 后处理（颗粒/暗角，契约 §1 指定的那一层），第 0 帧强度为 0，
##     所以首帧就是底图本身，判据 ≤2/255 能过。
##
## 暂停语义（只有一种，别混）：
##   根节点 process_mode = ALWAYS；所有 Tween 都 create_tween() 绑在本节点上（继承 ALWAYS）；
##   _process 里的粒子推进也用 delta 累加。→ 树被 paused 时过场照样跑自己的表。
##   退出前必须把 paused 复位（契约 §1 第 1 条坑），本类统一在 _exit_to() 里做。
##
## 四条硬指标：可跳过 / 首末帧对齐 / 不依赖外部时间（全 Tween 相对时间 + delta）/ 分辨率自适应。

signal finished()

const S_FILM := "res://assets/video/shaders/promo_film.gdshader"
const FONT_SERIF := "res://assets/fonts/NotoSerifSC-Bold.otf"
const FONT_SANS := "res://assets/fonts/NotoSansSC-Regular.otf"
const ART_SCRIPT := preload("res://scripts/story/art_backdrop.gd")
const WEATHER_SCRIPT := preload("res://scripts/story/weather_layer.gd")

## HUD 排版设计空间（契约：字幕/字标按 1920 空间排版，整块等比缩到当前视口）
const HUD_DESIGN := Vector2(1920.0, 1080.0)
## 收场/首帧黑场色。**以工程 clear color 为准**：project.godot 里是
## `Color(0.0431373, 0.0784314, 0.12549)` = #0B1420（契约文里写的 #0B141F 差 1，按工程值走才对得上同色判据）。
const END_COLOR := Color(0.0431373, 0.0784314, 0.12549)

@export_group("底图与天象")
## 直接指定底图路径（优先）。空则按 scene_id + side + weather_mode 走 ArtBackdrop 的场景表。
@export var base_tex := ""
@export var scene_id := ""
@export var scene_side := "micro"
@export var weather_mode := "calm"
## < 0 表示用 WeatherLayer.DEFAULT_INTENSITY
@export var weather_intensity := -1.0

@export_group("时长与镜头")
@export var total_seconds := 4.0
@export var push_from := 1.00
@export var push_to := 1.10
## 横移（px，设计=视口像素，正数向右）
@export var pan_px := 0.0
## 升降（px，正数向上）
@export var lift_px := 0.0
## 末段震感：时长与振幅（0 = 不震）
@export var shake_last := 0.0
@export var shake_px := 0.0
## 末段压黑时长（0 = 不压黑；P3 洪水用 0.4）
@export var fade_to_black := 0.0
## 收尾交叉换图（P1 = ch1_end）与时长
@export var cross_to_tex := ""
@export var cross_duration := 0.55

@export_group("字幕")
@export var subtitle := ""
@export var subtitle_at := 0.6
## < 0 表示不在片中退场
@export var subtitle_out_at := -1.0

@export_group("退出")
@export var next_path := ""
## 下一章的数据路径（**.json，不是场景路径**）。取值只抄《章节流顺序表-v1》§1，不许自己猜：
## ChapterPoints 的出口只认 `GameState.pending_chapter_points_next` 里的 JSON 路径，
## 只填 next_path = ChapterPoints.tscn 而这里留空 → ChapterPoints 读到空串 → **静默回标题**，
## 门禁看不出来（场景都能加载）。写法 B（表 §3）：退出前写 pending 值，再切 ChapterPoints。
@export var next_chapter_data := ""
@export var exit_duration := 0.2
@export_multiline var reduce_motion_note := ""
## 「减少动效」打开时整段压到这个时长（契约：不砍掉，只压缩）
@export var reduce_motion_total := 0.6
## Fx（promo_film 后处理：颗粒 + 暗角）。**默认关闭**——
## 项目已有全局后处理 `PostProcess`（autoload，CanvasLayer layer=100）在每一屏上做暗角/颗粒/冷暖分级，
## 过场再叠一层就是双重暗角 + 双重颗粒 + 二次采样，画面会糊。
## 只有全局后处理被关掉时才把这一层打开兜底。
@export var enable_fx := false
## 天象层开关（验收对照用：关掉就能单独量底图对齐误差）
@export var enable_weather := true

var art: Node
var weather: Node
var fx: ColorRect
var hud: Control
var hud_space: Control
var sub: Label
var skip_btn: Button
var black: ColorRect

var _dur := 4.0
var _paused_by_me := false
var _done := false
var _shaking := false
var _rng := RandomNumberGenerator.new()
var _tweens: Array[Tween] = []
var _quit_on_finish := false
var _hold := false
var _reduce := false
## 过场自己的相对时间（delta 累加，不读系统时钟）——抓帧工具与字幕排期都以它为准
var elapsed := 0.0


func _ready() -> void:
	layer = 64                                    # 契约：不许改这个数
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	_reduce = GameState.is_reduce_motion()
	for raw in OS.get_cmdline_user_args():
		var s := str(raw)
		if s == "--cutscene-quit":
			_quit_on_finish = true
		elif s == "--cutscene-hold":
			_hold = true          # 抓帧工具用：不暂停树、播完不退出，退出时机由工具掌握
		elif s == "--no-fx":
			enable_fx = false
		elif s == "--no-weather":
			enable_weather = false
	_dur = reduce_motion_total if _reduce else maxf(total_seconds, 0.05)
	_build_shield()
	_build_art()
	_build_weather()
	_build_fx()
	_build_hud()
	_build_black()
	_build_skip()
	_fit()
	get_viewport().size_changed.connect(_fit)   # CanvasLayer 没有 resized 信号
	if pause_during_playback():
		get_tree().paused = true
		_paused_by_me = true
	_start_timeline()
	set_process(true)
	set_process_unhandled_input(true)
	print(_ready_log())


## 打印一下实际时长，方便录制脚本核对
func _ready_log() -> String:
	return "[过场] %s  时长=%.2fs%s" % [name, _dur, "（减少动效）" if _reduce else ""]


func pause_during_playback() -> bool:
	# 播放期间把树暂停，挡住下面的游戏内容；本类根节点 ALWAYS，自己照跑。
	if _quit_on_finish or _hold:
		return false
	return true


# ---------- 节点构建 ----------

## ① 输入屏蔽：全屏 STOP，吞掉一切点击；点击本身不跳过（跳过只认跳过键/跳过按钮）。
func _build_shield() -> void:
	var shield := ColorRect.new()
	shield.name = "Shield"
	shield.color = Color(0, 0, 0, 0)
	shield.mouse_filter = Control.MOUSE_FILTER_STOP
	shield.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(shield)
	shield.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_art() -> void:
	art = ART_SCRIPT.new()
	art.name = "Art"
	add_child(art)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if base_tex != "":
		art.show_texture(base_tex, true)
	else:
		art.show_scene(scene_id, scene_side, weather_mode, true)


func _build_weather() -> void:
	if not enable_weather:
		return
	weather = WEATHER_SCRIPT.new()
	weather.name = "Weather"
	add_child(weather)
	var mode := weather_mode
	weather.set_mode(mode, weather_intensity)
	# 天象层自己会在 0.6s 内把雨丝 α 拉到目标值（第 0 帧 α=0，判据 1 不受影响）；
	# 但暗色蒙版是「切模式即跳变」，这里手动从 0 淡入，避免 0.2s 处一次可见的亮度台阶。
	var dark := weather.get_node_or_null("Darkness") as ColorRect
	if dark != null:
		var target := dark.color
		dark.color = Color(target.r, target.g, target.b, 0.0)
		var tw := _tw()
		tw.tween_property(dark, "color:a", target.a, 0.0 if _reduce else 0.55)


func _build_fx() -> void:
	if not enable_fx:
		return
	fx = ColorRect.new()
	fx.name = "Fx"
	fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load(S_FILM)
	mat.set_shader_parameter("grain_amt", 0.0)
	mat.set_shader_parameter("vignette", 0.0)
	mat.set_shader_parameter("ca_px", 0.0)
	mat.set_shader_parameter("flare_pos", 2.0)
	mat.set_shader_parameter("time_s", 0.0)
	fx.material = mat
	add_child(fx)
	fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_hud() -> void:
	hud = Control.new()
	hud.name = "Hud"
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hud)
	hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	hud_space = Control.new()
	hud_space.name = "HudSpace"
	hud_space.size = HUD_DESIGN
	hud_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(hud_space)

	sub = Label.new()
	sub.name = "Subtitle"
	sub.text = subtitle
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub.add_theme_font_override("font", load(FONT_SERIF))
	sub.add_theme_font_size_override("font_size", 38)
	sub.add_theme_color_override("font_color", Color("#E9DDBE"))
	sub.add_theme_color_override("font_outline_color", END_COLOR)
	sub.add_theme_constant_override("outline_size", 6)
	sub.size = Vector2(HUD_DESIGN.x - 320.0, 64.0)
	sub.position = Vector2(160.0, HUD_DESIGN.y - 176.0)
	sub.modulate.a = 0.0
	hud_space.add_child(sub)


## 压黑层：在 Hud 之上、跳过按钮之下（跳过按钮任何时候都点得到）
func _build_black() -> void:
	black = ColorRect.new()
	black.name = "Black"
	black.color = Color(END_COLOR.r, END_COLOR.g, END_COLOR.b, 0.0)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_skip() -> void:
	skip_btn = Button.new()
	skip_btn.name = "Skip"
	# 队规（11-01）：箭头一律出图不进文案——三款字体都没有 U+25B8，写进字里就是豆腐块。
	# 过场是「随时可跳」的次要动作，右侧留白本身已经暗示方向，这里只留「跳过」两字。
	skip_btn.text = "跳过"
	skip_btn.flat = true
	skip_btn.focus_mode = Control.FOCUS_NONE
	skip_btn.mouse_filter = Control.MOUSE_FILTER_STOP
	skip_btn.add_theme_font_override("font", load(FONT_SANS))
	skip_btn.add_theme_font_size_override("font_size", 26)
	skip_btn.add_theme_color_override("font_color", Color(0.86, 0.84, 0.78, 0.62))
	skip_btn.add_theme_color_override("font_hover_color", Color(0.96, 0.93, 0.85, 0.95))
	skip_btn.add_theme_color_override("font_pressed_color", Color(0.98, 0.86, 0.52, 1.0))
	skip_btn.size = Vector2(200.0, 52.0)
	hud_space.add_child(skip_btn)
	skip_btn.position = Vector2(HUD_DESIGN.x - 200.0 - 64.0, HUD_DESIGN.y - 52.0 - 56.0)
	skip_btn.modulate.a = 0.0
	skip_btn.pressed.connect(skip)


# ---------- 分辨率自适应 ----------

func _fit() -> void:
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 1.0 or vp.y <= 1.0:
		return
	var s := minf(vp.x / HUD_DESIGN.x, vp.y / HUD_DESIGN.y)
	hud_space.scale = Vector2(s, s)
	hud_space.position = (vp - HUD_DESIGN * s) * 0.5
	if fx != null and fx.material != null:
		(fx.material as ShaderMaterial).set_shader_parameter("res", vp)
	_place_art(_last_progress())


func _vp() -> Vector2:
	return get_viewport().get_visible_rect().size


var _cam_p := 0.0


func _last_progress() -> float:
	return _cam_p


# ---------- 时间轴（全部相对时间） ----------

func _tw() -> Tween:
	var tw := create_tween()
	tw.bind_node(self)          # self 是 ALWAYS → 树暂停也不停，语义唯一
	_tweens.append(tw)
	return tw


func _start_timeline() -> void:
	# 镜头：0→1 进度，缓入缓出自己算（apply_camera 内部），这里保持线性时间
	var tc := _tw()
	tc.tween_method(_set_cam_t, 0.0, _dur, _dur).set_trans(Tween.TRANS_LINEAR)

	# Fx 渐入（第 0 帧为 0，保证首帧就是底图）
	var tf := _tw()
	tf.tween_method(_set_fx, 0.0, 1.0, 0.0 if _reduce else minf(0.6, _dur * 0.2))

	# 字幕：浮上 + 淡入；按需淡出
	if subtitle != "":
		if _reduce:
			sub.modulate.a = 1.0
		else:
			var y0 := sub.position.y
			sub.position.y = y0 + 14.0
			var ta := _tw()
			ta.tween_interval(subtitle_at)
			ta.tween_property(sub, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE)
			var ty := _tw()
			ty.tween_interval(subtitle_at)
			ty.tween_property(sub, "position:y", y0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			if subtitle_out_at > 0.0:
				var tb := _tw()
				tb.tween_interval(subtitle_out_at)
				tb.tween_property(sub, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_SINE)

	# 跳过提示：0.8s 后浮出（第 0 帧不能有字，否则首帧对不上底图）
	var ts := _tw()
	ts.tween_interval(0.0 if _reduce else 0.8)
	ts.tween_property(skip_btn, "modulate:a", 1.0, 0.35)

	# 末段震感（开关式）
	if shake_px > 0.0 and shake_last > 0.01 and not _reduce:
		var tsh := _tw()
		tsh.tween_interval(maxf(_dur - shake_last, 0.0))
		tsh.tween_callback(func() -> void: _shaking = true)
		var tsh2 := _tw()
		tsh2.tween_interval(_dur)
		tsh2.tween_callback(func() -> void: _shaking = false)

	# 收尾交叉换图（P1 → ch1_end）
	if cross_to_tex != "":
		var tx := _tw()
		tx.tween_interval(maxf(_dur - cross_duration, 0.0))
		tx.tween_callback(func() -> void: art.show_texture(cross_to_tex, false))

	# 末段压黑（P3）
	if fade_to_black > 0.01:
		var tk := _tw()
		tk.tween_interval(maxf(_dur - fade_to_black, 0.0))
		tk.tween_property(black, "color:a", 1.0, fade_to_black).set_trans(Tween.TRANS_LINEAR)

	# 收尾
	var te := _tw()
	te.tween_interval(_dur)
	te.tween_callback(_on_playback_end)


func _set_cam_t(t: float) -> void:
	var p := _camera_progress(t)
	_cam_p = p
	_place_art(p)
	if fx != null and fx.material != null:
		var mat := fx.material as ShaderMaterial
		mat.set_shader_parameter("time_s", t)


## 子类可覆写（P0：0–1.0s 不动，1.0–6.0s 才推）
func _camera_progress(t: float) -> float:
	return clampf(t / maxf(_dur, 0.01), 0.0, 1.0)


func _ease_in_out(x: float) -> float:
	var c := clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


## 镜头：推轨 + 横移/升降，作用在 Art 容器上（内含双层交叉淡入，一起缩放）
func _place_art(p: float) -> void:
	if art == null:
		return
	var e := _ease_in_out(p)
	var sc := lerpf(push_from, push_to, e)
	var vp := _vp()
	var c := vp * 0.5
	var ctl := art as Control
	ctl.pivot_offset = c
	ctl.scale = Vector2(sc, sc)
	# 铺满钳位：任何参数组合都不许露黑边
	var max_pan := maxf(c.x * (sc - 1.0), 0.0)
	var max_lift := maxf(c.y * (sc - 1.0), 0.0)
	var px := clampf(pan_px * e, -max_pan, max_pan)
	var py := clampf(-lift_px * e, -max_lift, max_lift)
	ctl.position = Vector2(-(sc - 1.0) * c.x + px, -(sc - 1.0) * c.y + py)


func _set_fx(v: float) -> void:
	if fx == null or fx.material == null:
		return
	var mat := fx.material as ShaderMaterial
	mat.set_shader_parameter("grain_amt", 0.05 * v)
	mat.set_shader_parameter("vignette", 0.26 * v)


func _process(delta: float) -> void:
	elapsed += delta
	if _shaking and not _done:
		offset = Vector2(_rng.randf_range(-shake_px, shake_px), _rng.randf_range(-shake_px, shake_px))
	elif offset != Vector2.ZERO:
		offset = Vector2.ZERO


# ---------- 跳过与退出 ----------

func _unhandled_input(event: InputEvent) -> void:
	if _done:
		return
	var pressed := false
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
		pressed = true
	elif event is InputEventKey:
		var k := event as InputEventKey
		pressed = k.pressed and not k.echo
	elif event is InputEventMouseButton:
		pressed = (event as InputEventMouseButton).pressed
	elif event is InputEventScreenTouch:
		pressed = (event as InputEventScreenTouch).pressed
	if pressed:
		get_viewport().set_input_as_handled()
		skip()


## 任意时刻跳过：不播收尾、不等淡出，立刻切下一屏
func skip() -> void:
	if _done:
		return
	_done = true
	_kill_tweens()
	_exit_to(next_path, 0.01)


func _on_playback_end() -> void:
	if _done:
		return
	_done = true
	_kill_tweens()
	if _quit_on_finish or next_path == "":
		finished.emit()
		if _quit_on_finish:
			await get_tree().process_frame
			await get_tree().process_frame
			get_tree().quit()
		return
	_exit_to(next_path, exit_duration)


## 契约第一条坑：解除暂停必须在切下一屏之前
func _exit_to(path: String, duration: float) -> void:
	_release_pause()
	offset = Vector2.ZERO
	if skip_btn != null:
		skip_btn.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 章节流：必须在切场景**之前**把 pending 值写进去（ChapterPoints 进 _ready 才读不到就晚了）
	if next_chapter_data != "":
		GameState.pending_chapter_points_next = next_chapter_data
	if path != "":
		SceneRouter.goto_scene(path, duration)
	finished.emit()


func _release_pause() -> void:
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false


func _kill_tweens() -> void:
	for tw in _tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_tweens.clear()


func _exit_tree() -> void:
	_release_pause()


func is_done() -> bool:
	return _done


func total_seconds_actual() -> float:
	return _dur
