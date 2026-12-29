extends Control
## 结局页：读 data/endings.json，按 grade_rules 评档，展示文案 / 科学要点 / 免责声明 / 制作名单。
## 文案、阈值、按钮名都在 JSON 里，改文案不用改代码。

const ENDINGS_PATH := "res://data/endings.json"
const ART_DIR := "res://assets/art/endings/%s.png"
const ART_DIM := 0.46          # 统一压暗：正文压在图上，先保证可读
const ART_TOP_SCRIM := 0.55    # 顶栏区域再压一层（标题是亮色，不能落在亮处）
const ART_BOTTOM_SCRIM := 0.58 # 按钮区同理

@onready var title_label: Label = $Header/Rows/TitleLabel
@onready var grade_label: Label = $Header/Rows/GradeLabel
@onready var stats_label: RichTextLabel = $Header/Rows/StatsLabel
@onready var subtitle_label: Label = $Scroll/VBox/SubtitleLabel
@onready var body_label: RichTextLabel = $Scroll/VBox/BodyLabel
@onready var points_title: Label = $Scroll/VBox/PointsTitle
@onready var points_label: RichTextLabel = $Scroll/VBox/PointsLabel
@onready var hint_label: Label = $Scroll/VBox/HintLabel
@onready var disclaimer_label: Label = $Scroll/VBox/DisclaimerLabel
@onready var credits_label: RichTextLabel = $Scroll/VBox/CreditsLabel
@onready var replay_btn: Button = $Buttons/ReplayBtn
@onready var title_btn: Button = $Buttons/TitleBtn

var _data: EndingData


func _ready() -> void:
	replay_btn.pressed.connect(_on_replay_pressed)
	title_btn.pressed.connect(_on_title_pressed)
	# 五态皮肤：这两个是压在插画上的次要动作，用木牌「secondary」档
	BtnSkin.apply(replay_btn, "secondary")
	BtnSkin.apply(title_btn, "secondary")
	_populate()
	_fix_header_layout()
	if not _card_mode:
		replay_btn.grab_focus()


## 顶栏三行行高：RichTextLabel 的 fit_content 会低估高度，导致「评档」和三项数值叠在一起
## （11-01 实拍 ch1_end 抓到的重叠），这里给死行高，Header 区也整体加高。
func _fix_header_layout() -> void:
	var header := get_node_or_null("Header") as MarginContainer
	var rows := get_node_or_null("Header/Rows") as VBoxContainer
	if rows != null:
		rows.add_theme_constant_override("separation", 8)
	if title_label != null:
		title_label.custom_minimum_size = Vector2(0, 52)
	if grade_label != null:
		grade_label.custom_minimum_size = Vector2(0, 34)
	if stats_label != null:
		stats_label.custom_minimum_size = Vector2(0, 30)
	if header != null:
		header.offset_bottom = 186.0
	var scroll := get_node_or_null("Scroll") as ScrollContainer
	if scroll != null:
		scroll.offset_top = 196.0
		# 口径（UI v3 §5.1）：长文本可滚，但**不许出现滚动条**——滚轮照常滚，条一根不留
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER


func _populate() -> void:
	var ending_id := GameState.pending_ending_id
	if ending_id == "":
		ending_id = "ch1_end"
	_apply_art(ending_id)
	_data = EndingData.load_file(ENDINGS_PATH)
	stats_label.text = GameState.stats_bbcode(ending_id.begins_with("ch3"))
	if not _data.is_loaded():
		title_label.text = "章末"
		grade_label.text = "（结局数据缺失：data/endings.json 未找到）"
		return
	var ending := _data.get_ending(ending_id)
	var grade := _data.pick_grade(ending, GameState.stats)
	var grade_info := _data.grade_data(ending, grade)
	# 第三章三结局是平铺结构（title/subtitle/body/points，不分档）：直接用条目本身当内容
	var flat := (grade_info as Dictionary).is_empty()
	if flat:
		grade_info = ending

	# 科学要点归城志页，名单/致谢只在最终结局页，免责只在有医疗措辞的屏（结局/图鉴）。
	if ending_id == "ch1_end" or ending_id == "ch2_end":
		_build_chapter_card(ending, grade_info, ending_id)
		return

	title_label.text = str(ending.get("title", "章末"))
	grade_label.text = "■ " + str(grade_info.get("title", ""))
	grade_label.visible = not flat
	grade_label.add_theme_color_override("font_color", _grade_color(grade))
	# 章节成就 + 下一章入口（第一章 → 第二章 → 第三章）
	if ending_id == "ch1_end" or ending_id == "ch2_end":
		GameState.unlock_achievement("chapter_done")
	_add_next_chapter_button(ending_id)
	subtitle_label.text = str(grade_info.get("subtitle", ""))
	body_label.text = _join_lines(grade_info.get("body", []))

	var lines: Array[String] = []
	for point in grade_info.get("points", []):
		# 屏幕上不再出现行末「〔来源卡 Sx〕」括号小字：来源归图鉴卡承载，正文只留一句清楚的话。
		lines.append("· " + str(point.get("text", "")))
	points_label.text = "\n\n".join(PackedStringArray(lines))
	points_title.visible = not lines.is_empty()
	points_label.visible = not lines.is_empty()

	hint_label.text = str(grade_info.get("next_hint", ""))
	hint_label.visible = hint_label.text != ""
	disclaimer_label.text = _data.disclaimer(false)
	credits_label.text = _data.credits_text()
	replay_btn.text = _data.button_label("replay", "再走一遍")
	title_btn.text = _data.button_label("title", "回标题")


## 结局插画做全屏底（不裁主体）：EXPAND_IGNORE_SIZE + KEEP_ASPECT_COVERED，图缺失保持原渐变底
func _apply_art(ending_id: String) -> void:
	var bg := get_node_or_null("Bg") as TextureRect
	if bg == null:
		return
	var path := ART_DIR % ending_id
	if not ResourceLoader.exists(path):
		return   # 没有这张图就保持原渐变底，不 push_error（结局页永远能打开）
	bg.texture = load(path)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var dim := ColorRect.new()
	dim.name = "ArtDim"
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dim.color = Color(0.027, 0.043, 0.078, ART_DIM)
	add_child(dim)
	move_child(dim, bg.get_index() + 1)
	# 上/下各一层竖向渐变：标题与按钮压在暗处，中间留给插画
	_scrim(Color(0, 0, 0, ART_TOP_SCRIM), 0.0, 0.42, bg.get_index() + 2)
	_scrim(Color(0, 0, 0, ART_BOTTOM_SCRIM), 0.58, 1.0, bg.get_index() + 3)


func _scrim(color: Color, from_y: float, to_y: float, at: int) -> void:
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	grad.colors = PackedColorArray([color, Color(color.r, color.g, color.b, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.width = 8
	tex.height = 128
	tex.fill_from = Vector2(0.5, from_y)
	tex.fill_to = Vector2(0.5, to_y)
	var rect := TextureRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(rect)
	move_child(rect, at)


# ---------- 章末卡（演出，不是报表：一屏只有一句话和一个箭头） ----------

const CARD_HEAD_SIZE := 64
const CARD_NAME_SIZE := 40
const CARD_LINE_SIZE := 22
const CARD_NEXT_SIZE := 22
const CARD_HINT_SIZE := 16
const CARD_TEXT_LEFT := 96.0
const CARD_BOLD := "res://assets/fonts/NotoSansSC-Bold.otf"

var _card_mode := false
var _card_advance: Callable = Callable()


func _build_chapter_card(ending: Dictionary, grade_info: Dictionary, ending_id: String) -> void:
	_card_mode = true
	for node_name in ["Header", "Scroll", "Buttons"]:
		var node := get_node_or_null(node_name) as CanvasItem
		if node != null:
			node.visible = false
	var title_full := str(ending.get("title", ""))
	var parts := title_full.split("·")
	var head := parts[0].strip_edges()
	var chapter_name := parts[1].strip_edges() if parts.size() > 1 else ""
	var one_line := str(grade_info.get("subtitle", "")).strip_edges()
	if one_line == "":
		one_line = str(grade_info.get("title", "")).strip_edges()
	var next_path := _next_chapter_path(ending_id)
	# 大字：这一屏唯一的最大字号
	var head_label := _card_label(head, CARD_HEAD_SIZE, Color("#EFE6D2"), true)
	head_label.position = Vector2(CARD_TEXT_LEFT, 236.0)
	head_label.size = Vector2(900, 88)
	if chapter_name != "":
		var name_label := _card_label(chapter_name, CARD_NAME_SIZE, Color("#D8C9A8"), true)
		name_label.position = Vector2(CARD_TEXT_LEFT + 4.0, 330.0)
		name_label.size = Vector2(900, 58)
	if one_line != "":
		var line := _card_label(one_line, CARD_LINE_SIZE, Color(0.86, 0.89, 0.93, 0.92), false)
		line.position = Vector2(CARD_TEXT_LEFT + 4.0, 412.0)
		line.size = Vector2(980, 36)
	# 右下角：小字 + 箭头（不是按钮）；整屏可点推进
	if next_path != "":
		# 看着是右下角一行小字 + 箭头，本体是一个 Button：键盘/手柄可达，测试也能按名字找到。
		var next := Button.new()
		next.name = "NextChapterBtn"
		# 文案里不再带「▸」（队规 11-01：箭头出图不进文案，三款字体都没有 U+25B8）。
		# 方向图标留给章末卡换皮那一步用 assets/ui/ending/btn_arrow.png 单独摆，
		# 这里先把 CTA 文案本身说清楚：标题已含「下一章 · 第 N 章」。
		next.text = _next_chapter_title(grade_info)
		next.flat = true
		next.focus_mode = Control.FOCUS_ALL
		next.add_theme_font_size_override("font_size", CARD_NEXT_SIZE)
		if ResourceLoader.exists(CARD_BOLD):
			next.add_theme_font_override("font", load(CARD_BOLD))
		next.add_theme_color_override("font_color", Color("#B8E62E"))
		next.add_theme_color_override("font_hover_color", Color("#E8F4A0"))
		next.add_theme_color_override("font_pressed_color", Color("#8FA82A"))
		next.add_theme_color_override("font_focus_color", Color("#E8F4A0"))
		next.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
		next.add_theme_constant_override("shadow_offset_x", 1)
		next.add_theme_constant_override("shadow_offset_y", 2)
		next.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		next.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		next.offset_left = -640.0
		next.offset_top = -132.0
		next.offset_right = -96.0
		next.offset_bottom = -92.0
		next.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		add_child(next)
		# 「▸ 下一章」是压在插画上的文字 CTA：走第二档皮肤，五态齐、不贴木牌
		BtnSkin.apply_text(next, Color("#B8E62E"), 22)
		next.pressed.connect(func() -> void: _advance_chapter(next_path))
		_card_advance = func() -> void: _advance_chapter(next_path)
	var hint := _card_label("Esc 回标题", CARD_HINT_SIZE, Color(1, 1, 1, 0.42), false)
	hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.offset_left = -300.0
	hint.offset_top = -72.0
	hint.offset_right = -96.0
	hint.offset_bottom = -48.0
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT


func _card_label(text: String, font_size: int, color: Color, bold: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if bold and ResourceLoader.exists(CARD_BOLD):
		label.add_theme_font_override("font", load(CARD_BOLD))
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 2)
	add_child(label)
	return label


func _next_chapter_path(ending_id: String) -> String:
	match ending_id:
		"ch1_end":
			return "res://data/chapter2.json"
		"ch2_end":
			return "res://data/chapter3.json"
	return ""


## 「第二章《城墙与巡逻队》」——从 next_hint 里取冒号前的章节名，不另造数据字段
func _next_chapter_title(grade_info: Dictionary) -> String:
	var hint := str(grade_info.get("next_hint", "")).replace(":", "：").strip_edges()
	var head := hint.split("：")[0].strip_edges()
	return head if head != "" else "继续"


func _advance_chapter(path: String) -> void:
	if path == "" or not FileAccess.file_exists(path):
		SceneRouter.goto_title()
		return
	# 章末演出序列（乙方案 · 2026-11-01）：章末卡之后先播 4 秒实时过场，
	# 过场退出自己写 pending_chapter_points_next 再进 ChapterPoints（见
	# docs/tech/过场接线-乙方案-给工程师-v1.md）。pending_ending_id 由 story.gd L650 设好，这里只读不写。
	match GameState.pending_ending_id:
		"ch1_end":
			SceneRouter.goto_scene("res://scenes/cutscene/CutP1OilRain.tscn")
			return
		"ch2_end":
			SceneRouter.goto_scene("res://scenes/cutscene/CutP2BuildWall.tscn")
			return
	# 其余 ending_id（含第三章 P3→Ending）一律保持原路径：直接滚科学要点
	SceneRouter.goto_chapter_points(path)


func _unhandled_input(event: InputEvent) -> void:
	if not _card_mode:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		if (event as InputEventKey).keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			_on_title_pressed()
			return
		if not _card_advance.is_null():
			get_viewport().set_input_as_handled()
			_card_advance.call()
	elif event is InputEventMouseButton and (event as InputEventMouseButton).pressed:
		if not _card_advance.is_null():
			get_viewport().set_input_as_handled()
			_card_advance.call()


func _join_lines(value: Variant) -> String:
	if typeof(value) != TYPE_ARRAY:
		return ""
	var parts: PackedStringArray = []
	for line in value:
		parts.append(str(line))
	return "\n\n".join(parts)


func _grade_color(grade: String) -> Color:
	match grade:
		"good":
			return Palette.MICRO_BENEFICIAL
		"bad":
			return Palette.MICRO_HARMFUL
		_:
			return Palette.WARN


func _on_replay_pressed() -> void:
	GameState.start_new_run()
	SceneRouter.goto_story()


## 章末「进入下一章」入口（数据存在才显示）：ch1 → ch2 → ch3，终章不给按钮
## 按钮文案读 endings.json 的 buttons 段（next_chapter / next_chapter_3），策划改文案不用动代码
func _add_next_chapter_button(ending_id: String) -> void:
	var next_path := ""
	var label := ""
	if ending_id == "ch1_end":
		next_path = "res://data/chapter2.json"
		label = _data.button_label("next_chapter", "进入第二章")
	elif ending_id == "ch2_end":
		next_path = "res://data/chapter3.json"
		label = _data.button_label("next_chapter_3", "进入第三章")
	if next_path == "" or not FileAccess.file_exists(next_path):
		return
	var btn := Button.new()
	btn.name = "NextChapterBtn"
	btn.text = label
	btn.custom_minimum_size = Vector2(240, 54)
	$Buttons.add_child(btn)
	$Buttons.move_child(btn, 0)
	btn.pressed.connect(func():
		if GameState.start_chapter(next_path):
			SceneRouter.goto_story())


func _on_title_pressed() -> void:
	SceneRouter.goto_title()
