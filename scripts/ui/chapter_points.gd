extends Control
## 章末「科学要点」演出（图像驱动，不是黑底幻灯片）：
##   每条 = 满屏插画（crossfade 0.6s + 3% Ken Burns 缓推）+ 底部文字带（黑→透明 0.72，同剧情页）+ 来源小字。
##   图缺失 → 退回纯黑 + 文字（不报错）。「减少动效」→ 不缓推、直接切图。
##   播完 → 进下一章（路径由 GameState.pending_chapter_points_next 带入）。

const POINTS_PATH := "res://data/endings.json"
## 章末滚屏唯一数据源（与等级无关）；章节卡/城志/结局继续读 endings.json，三处不交叉
const CLOSING_PATH := "res://data/chapter_closing.json"
const ART_DIR := "res://assets/art/points/"
const FADE_IN := 0.8
const HOLD := 2.0
const HANDOFF := 0.7
const BEAT := FADE_IN + HOLD + HANDOFF      # 3.3s / 条
const KEN_BURNS := 0.05
const TEXT_LEFT := 80.0
const TEXT_TOP := 556.0
const TEXT_WIDTH := 1120.0

const C_TEXT := Color(0.93, 0.94, 0.95, 0.97)
const C_CARD := Color(0.49, 0.71, 0.88, 0.85)
const C_HINT := Color(1, 1, 1, 0.34)
const C_HEAD := Color("#EFE6D2")

var _bg_a: TextureRect
var _bg_b: TextureRect
var _band: TextureRect
var _head: Label
var _text: Label
var _card: Label
var _hint: Label
var _points: Array[Dictionary] = []
var _finished := false
var _skipping := false
var _shot_dir := ""
var _reduced := false
var _tweens: Array[Tween] = []


func _ready() -> void:
	_reduced = GameState.is_reduce_motion()
	_build_layers()
	_collect_points()
	_parse_cli()
	if _shot_dir != "":
		_run_shots()
	else:
		_run_sequence()


# ---------- 层 ----------

func _build_layers() -> void:
	_bg_a = _make_bg()
	_bg_b = _make_bg()
	# 插图压暗 0.40（口径：亮度 0.40 + 底部暗场），保证字始终在暗底上
	var art_dim := ColorRect.new()
	art_dim.name = "ArtDim"
	art_dim.color = Color(0, 0, 0, 0.40)
	art_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(art_dim)
	_band = TextureRect.new()
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	grad.colors = PackedColorArray([Color(0, 0, 0, 0.0), Color(0, 0, 0, 0.86)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 8
	tex.height = 256
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	_band.texture = tex
	_band.expand_mode = TextureRect.EXPAND_IGNORE_SIZE   # 坑：不设会把细渐变钳回 64px
	_band.stretch_mode = TextureRect.STRETCH_SCALE
	_band.position = Vector2(0, 360)
	_band.size = Vector2(1280, 360)
	_band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_band)
	_head = _make_label(40, C_HEAD, true)
	_head.position = Vector2(TEXT_LEFT, 300)
	_head.size = Vector2(1120, 80)
	_text = _make_label(24, C_TEXT, false)
	_text.add_theme_constant_override("line_spacing", 12)   # 行距 1.5（24 × 1.5）
	_text.position = Vector2(TEXT_LEFT, TEXT_TOP)
	_text.size = Vector2(TEXT_WIDTH, 150)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card = _make_label(16, C_CARD, false)
	_card.position = Vector2(TEXT_LEFT, 682)
	_card.size = Vector2(TEXT_WIDTH, 26)
	_hint = _make_label(16, C_HINT, false)
	_hint.text = "任意键跳过"
	_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_hint.offset_left = -220.0
	_hint.offset_top = -56.0
	_hint.offset_right = -48.0
	_hint.offset_bottom = -28.0
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _make_bg() -> TextureRect:
	var bg := TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.pivot_offset = Vector2(640, 360)
	bg.modulate.a = 0.0
	add_child(bg)
	return bg


func _make_label(font_size: int, color: Color, bold: bool) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	if bold and ResourceLoader.exists("res://assets/fonts/NotoSansSC-Bold.otf"):
		label.add_theme_font_override("font", load("res://assets/fonts/NotoSansSC-Bold.otf"))
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	return label


# ---------- 数据 ----------

func _collect_points() -> void:
	var chapter := _chapter_number()
	var head_text := ""
	var lines: Array = []
	var raw := FileAccess.get_file_as_string(CLOSING_PATH)
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) == TYPE_DICTIONARY:
		var chapters: Dictionary = (parsed as Dictionary).get("chapters", {})
		var ch_data: Dictionary = chapters.get("ch%d" % chapter, {})
		head_text = str(ch_data.get("chapter_title", ""))
		lines = ch_data.get("lines", [])
	# 章末滚屏唯一数据源：chapter_closing.json（与等级无关）。
	# 配图三级兜底：image → fallback_image（开发期保险）→ 命名猜测 → 纯黑。
	var index := 0
	for item in lines:
		var line := item as Dictionary
		var text := str(line.get("text", ""))
		if bool(line.get("head", false)):
			head_text = text
			continue
		index += 1
		var card_value: Variant = line.get("card", "")
		var card := "" if card_value == null else str(card_value)
		var art := ""
		for field in ["image", "fallback_image"]:
			var value: Variant = line.get(field, null)
			if value != null and str(value) != "" and ResourceLoader.exists(str(value)):
				art = str(value)
				break
		if art == "":
			art = _find_art(chapter, index)
		_points.append({
			"text": text,
			"card": card,
			"art": art,
		})
	_head.text = head_text.replace("·", " · ")


func _chapter_number() -> int:
	match GameState.pending_ending_id:
		"ch2_end":
			return 2
		"ch3_selfheal", "ch3_scars", "ch3_crutch":
			return 3
	return 1


## 一行超过 30 字自动折两行（行距 1.5）：在 30 字前后最近的标点处断开，没标点就硬折
func _wrap_text(text: String) -> String:
	var limit := 30
	if text.length() <= limit or text.contains("\n"):
		return text
	var cut := -1
	var hi := mini(limit + 8, text.length() - 1)
	var lo := maxi(limit - 8, 1)
	var i := hi
	while i > lo:
		var ch := text.substr(i, 1)
		if ch == "，" or ch == "；" or ch == "。" or ch == "：" or ch == "、":
			cut = i + 1
			break
		i -= 1
	if cut <= 0:
		cut = limit
	return text.substr(0, cut) + "\n" + text.substr(cut)


## 配图查找：先找 ch{N}_p{i}_*.png（带描述名），再找 ch{N}_p{i}.png；都没有返回空 → 退回纯黑
func _find_art(chapter: int, index: int) -> String:
	var prefix := "ch%d_p%d" % [chapter, index]
	var exact := "%s%s.png" % [ART_DIR, prefix]
	if ResourceLoader.exists(exact):
		return exact
	var dir := DirAccess.open(ART_DIR)
	if dir == null:
		return ""
	for file_name in dir.get_files():
		if file_name.begins_with(prefix + "_") and file_name.ends_with(".png"):
			return ART_DIR + file_name
	return ""


# ---------- 演出 ----------

func _run_sequence() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	# 标题拍：无图，只出章节名
	_head.modulate.a = 0.0
	var tw_head := create_tween()
	tw_head.tween_property(_head, "modulate:a", 1.0, 0.5)
	await tw_head.finished
	await get_tree().create_timer(1.3 if not _reduced else 0.5).timeout
	if _skipping:
		_finish()
		return
	var tw_head_out := create_tween()
	tw_head_out.tween_property(_head, "modulate:a", 0.0, 0.4)
	await tw_head_out.finished
	for i in _points.size():
		if _skipping:
			break
		await _play_point(_points[i], i == 0)
	_finish()


func _play_point(point: Dictionary, first: bool) -> void:
	var art := str(point.get("art", ""))
	# 背景：crossfade（第一条没有旧图，直接淡入）
	if art != "":
		_crossfade(art, FADE_IN if not first else 0.8)
	_text.text = _wrap_text(str(point.get("text", "")))
	_card.text = ""
	_text.modulate.a = 0.0
	_card.modulate.a = 0.0
	_text.position.y = TEXT_TOP + 12.0
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(_text, "modulate:a", 1.0, 0.45)
	tw.tween_property(_card, "modulate:a", 1.0, 0.45)
	tw.tween_property(_text, "position:y", TEXT_TOP, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await get_tree().create_timer(FADE_IN).timeout
	await get_tree().create_timer(HOLD).timeout
	var out := create_tween()
	out.set_parallel(true)
	out.tween_property(_text, "modulate:a", 0.0, 0.35)
	out.tween_property(_card, "modulate:a", 0.0, 0.35)
	await out.finished
	await get_tree().create_timer(maxf(HANDOFF - 0.35, 0.05)).timeout


## 两张背景交替 crossfade；同时给新图挂 Ken Burns（减少动效时不推）
func _crossfade(path: String, seconds: float) -> void:
	var incoming := _bg_a
	var outgoing := _bg_b
	if _bg_a.modulate.a >= 0.5:
		incoming = _bg_b
		outgoing = _bg_a
	if not ResourceLoader.exists(path):
		return
	incoming.texture = load(path)
	incoming.modulate.a = 0.0
	incoming.scale = Vector2.ONE
	if not _reduced and seconds > 0.02:
		var kb := create_tween()
		_tweens.append(kb)
		kb.tween_property(incoming, "scale", Vector2(1.0 + KEN_BURNS, 1.0 + KEN_BURNS), BEAT) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	var tw := create_tween()
	_tweens.append(tw)
	tw.set_parallel(true)
	tw.tween_property(incoming, "modulate:a", 1.0, maxf(seconds, 0.01))
	if outgoing.modulate.a > 0.0:
		tw.tween_property(outgoing, "modulate:a", 0.0, maxf(seconds, 0.01))


func _unhandled_input(event: InputEvent) -> void:
	if _finished or _shot_dir != "":
		return
	var skip := false
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		skip = true
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		skip = true
	if skip:
		get_viewport().set_input_as_handled()
		_skipping = true
		for tw in _tweens:
			if tw != null and tw.is_valid():
				tw.kill()
		_finish()


func _finish() -> void:
	if _finished:
		return
	_finished = true
	if _shot_dir != "":
		return   # 截图模式只演不跳场景
	var next_path := GameState.pending_chapter_points_next
	GameState.pending_chapter_points_next = ""
	if next_path != "" and FileAccess.file_exists(next_path) and GameState.start_chapter(next_path):
		SceneRouter.goto_story(0.35)
	else:
		SceneRouter.goto_title(0.35)


# ---------- 截图 ----------

func _parse_cli() -> void:
	for raw in OS.get_cmdline_user_args():
		var arg := str(raw)
		if arg.begins_with("--points-shot"):
			var value := arg.substr("--points-shot".length()).trim_prefix("=").strip_edges().trim_prefix("\"").trim_suffix("\"")
			_shot_dir = "res://docs/tech/points" if value == "" else value
	if _shot_dir != "":
		_shot_dir = ProjectSettings.globalize_path(_shot_dir)


func _run_shots() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(_shot_dir)
	_run_sequence()   # 真跑演出（_finish 在截图模式下不切场景）
	var start := 2.7   # 标题拍结束时间
	var marks: Array[float] = [start + 1.6, start + BEAT + 1.6, start + BEAT * 2.0 + 1.6]
	var previous := 0.0
	for mark in marks:
		await get_tree().create_timer(maxf(mark - previous, 0.05)).timeout
		previous = mark
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := _shot_dir.path_join("points-t%05d.png" % int(round(mark * 100.0)))
		img.save_png(path)
		print("POINTS_SHOT t=%.2f path=%s" % [mark, path])
	get_tree().quit()
