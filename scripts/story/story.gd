extends Control
## 剧情场景：订阅 DialogueRunner 的信号做表现（双线背景 / 头像槽 / 打字机 / 分支 / HUD / 自动存档）。
## 本脚本只管表现与输入，剧本逻辑全在 DialogueRunner。

@onready var bg_micro: TextureRect = $BgMicro
@onready var bg_reality: TextureRect = $BgReality
@onready var chapter_label: Label = $TopBar/ChapterLabel
@onready var stats_label: RichTextLabel = $TopBar/StatsLabel
@onready var portrait_label: Label = $PortraitArea/PortraitPanel/PortraitLabel
@onready var portrait_icon_micro: Control = $PortraitArea/PortraitPanel/IconMicro
@onready var portrait_icon_player: Control = $PortraitArea/PortraitPanel/IconPlayer
@onready var speaker_row: HBoxContainer = $DialoguePanel/VBox/SpeakerRow
@onready var speaker_label: Label = $DialoguePanel/VBox/SpeakerRow/SpeakerLabel
@onready var tag_label: Label = $DialoguePanel/VBox/SpeakerRow/TagLabel
@onready var text_label: TypewriterLabel = $DialoguePanel/VBox/TextLabel
@onready var continue_hint: Label = $DialoguePanel/VBox/BottomRow/ContinueHint
@onready var choices_box: VBoxContainer = $DialoguePanel/VBox/Choices
@onready var dialogue_panel: PanelContainer = $DialoguePanel

var runner: DialogueRunner
var art: ArtBackdrop
var props: PropLayer
var weather: WeatherLayer
var codex: Control
var _card_chip: Button
var _codex_btn: Button
var _portrait_art: TextureRect
var _current_card := ""
var _pending_choices: Array = []
var _choices_visible := false
var _current_side := "reality"
var _current_scene := ""
var _auto_mode := false
var _auto_timer := 0.0
var _skip_timer := 0.0
var _auto_btn: Button
var _node_data: Dictionary = {}
var _interaction: Control
var _interaction_active := false


func _ready() -> void:
	_setup_layers()
	_setup_hud_extras()
	_setup_portrait_art()
	_apply_doc_style()
	runner = DialogueRunner.new()
	runner.name = "DialogueRunner"
	add_child(runner)
	runner.node_started.connect(_on_node_started)
	runner.choices_ready.connect(_on_choices_ready)
	runner.action_requested.connect(_on_action_requested)
	runner.script_finished.connect(_on_script_finished)
	text_label.typing_finished.connect(_on_typing_finished)
	GameState.stat_changed.connect(_on_stat_changed)
	GameState.achievement_unlocked.connect(_on_achievement_unlocked)
	_refresh_stats()
	_start_story()


## 文牍风（UI 设计系统 v2 · Disco Elysium 口径）：对话不做卡片——
## 面板只留一条 1px 收线 + 极淡底，说话人小号加字距，正文宽栏（文字墙），选项编号行。
func _apply_doc_style() -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.027, 0.043, 0.078, 0.82)
	sb.border_width_top = 1
	sb.border_color = Color("#24365C")
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 8.0
	sb.content_margin_right = 8.0
	sb.content_margin_top = 14.0
	sb.content_margin_bottom = 12.0
	dialogue_panel.add_theme_stylebox_override("panel", sb)
	# 说话人：16 号、次要灰、字距 +2（小字加字距才不糊）
	speaker_label.add_theme_font_size_override("font_size", 16)
	speaker_label.add_theme_color_override("font_color", Color("#8FA3B8"))
	var variation := FontVariation.new()
	variation.base_font = speaker_label.get_theme_font("font")
	variation.spacing_glyph = 2
	speaker_label.add_theme_font_override("font", variation)
	# 正文：22 号，行距放开（1.75），宽栏文字墙
	text_label.add_theme_font_size_override("normal_font_size", 24)
	text_label.add_theme_constant_override("line_separation", 8)
	# 选项行紧排（每行自带底细线）
	choices_box.add_theme_constant_override("separation", 2)
	# 质感层：插画背景之上叠纸纹与暗角（不铺底色，不挡内容）
	DocPaper.attach(self, false, true, false)
	_apply_story_v3()


## UI 设计系统 v3（剧情向）：屏幕属于世界——常驻顶栏删掉，对话框变底部渐变文本带，
## 选项改右侧纵列，数值缩成左下三个小圆点，继续提示是右下角一个呼吸的 ▾。
func _apply_story_v3() -> void:
	# ① 删常驻顶栏
	var top_bar: Control = get_node_or_null("TopBar")
	if top_bar != null:
		top_bar.visible = false
	# ② 底部渐变文本带（无边框、无卡片）：1×64 黑→透明，压在画面下沿
	dialogue_panel.anchor_top = 1.0
	dialogue_panel.anchor_bottom = 1.0
	dialogue_panel.offset_left = 0.0
	dialogue_panel.offset_right = 0.0
	dialogue_panel.offset_top = -200.0
	dialogue_panel.offset_bottom = 0.0
	var grad := Image.create(1, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var a := float(y) / 63.0
		grad.set_pixel(0, y, Color(0.016, 0.027, 0.043, 0.72 * pow(a, 1.4)))
	var band := StyleBoxTexture.new()
	band.texture = ImageTexture.create_from_image(grad)
	band.content_margin_left = 80.0
	band.content_margin_right = 420.0
	band.content_margin_top = 28.0
	band.content_margin_bottom = 22.0
	dialogue_panel.add_theme_stylebox_override("panel", band)
	# 说话人：16 号 + 字距 2 + 2×24 角色识别色竖线（不再是方块）
	if speaker_row.get_node_or_null("SpeakerLine") == null:
		var line := ColorRect.new()
		line.name = "SpeakerLine"
		line.color = Color("#4EC9E8")
		line.custom_minimum_size = Vector2(2, 24)
		line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		speaker_row.add_child(line)
		speaker_row.move_child(line, 0)
	else:
		var existing: ColorRect = speaker_row.get_node("SpeakerLine")
		existing.custom_minimum_size = Vector2(2, 24)
		existing.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# 正文：22 号，行距 1.75，最宽 880
	text_label.custom_minimum_size = Vector2(0, 0)
	text_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# ③ 立绘：把旧的「卡片占位」整块撤掉，换成右侧真立绘舞台（见 _setup_portrait_art）
	var portrait_area: Control = get_node_or_null("PortraitArea")
	if portrait_area != null:
		portrait_area.visible = false
	# ④ 选项：搬出对话框，改右侧纵列
	if choices_box.get_parent() != self:
		var old_parent := choices_box.get_parent()
		old_parent.remove_child(choices_box)
		add_child(choices_box)
	choices_box.anchor_left = 0.0
	choices_box.anchor_top = 0.0
	choices_box.anchor_right = 0.0
	choices_box.anchor_bottom = 0.0
	choices_box.position = Vector2(880, 420)
	choices_box.size = Vector2(360, 260)
	choices_box.custom_minimum_size = Vector2(360, 0)
	choices_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	choices_box.add_theme_constant_override("separation", 6)
	# ⑤ 继续提示：右下角一个呼吸的「继续」图（复用原节点，不再做按钮）。
	# 原来这里是 U+25BE「▾」——主字体没有这个码位，真机上就是豆腐块（队规 11-01：
	# 箭头/勾叉/项目符号一律出图，不进文案）。**节点类型不动**：还是那个 Label，
	# 六处 `continue_hint.visible = …` 一处都不用改，呼吸 tween 仍驱动同一个 modulate:a。
	_apply_continue_icon(continue_hint)
	var tw := create_tween().set_loops()
	tw.tween_property(continue_hint, "modulate:a", 0.35, 0.9)
	tw.tween_property(continue_hint, "modulate:a", 0.9, 0.9)
	# 来源卡入口改成「有载体的行内小牌」（美术师 11-01：浮着的无框小字读起来是脏的，
	# 字得有东西托着）。皮肤在创建处走 BtnSkin.apply_plaque，这里不再抹成无框。
	# 三桥数值的三个 8px 小圆点已删除（美术师 11-01：没载体、玩家读不懂；剧情页不常驻数值，
	# 数值看三桥页和城志。删调用而不只是藏起来，免得以后又被谁打开。）
	# ⑧ 右侧选项暗部承托：竖直渐变（右深左透明），让选项永远读得清
	if get_node_or_null("ChoiceScrim") == null:
		var ramp := Image.create(64, 1, false, Image.FORMAT_RGBA8)
		for x in 64:
			var t := float(x) / 63.0
			ramp.set_pixel(x, 0, Color(0.012, 0.020, 0.035, 0.78 * pow(t, 1.2)))
		var scrim := TextureRect.new()
		scrim.name = "ChoiceScrim"
		scrim.texture = ImageTexture.create_from_image(ramp)
		scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		scrim.stretch_mode = TextureRect.STRETCH_SCALE
		scrim.anchor_left = 0.0
		scrim.anchor_top = 0.0
		scrim.anchor_right = 0.0
		scrim.anchor_bottom = 0.0
		scrim.position = Vector2(820, 120)
		scrim.size = Vector2(460, 520)
		scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(scrim)
		# 层级口径：背景/天象之上、文字之下——直接插到对话框前面，不再按序号瞎猜
		var panel := get_node_or_null("DialoguePanel")
		if panel != null:
			move_child(scrim, panel.get_index())
		else:
			move_child(scrim, mini(5, get_child_count() - 1))
	_build_codex_plaque()
	if _codex_btn != null:
		_codex_btn.visible = false


## 图鉴入口＝世界里的物件：右缘一块木牌，1px 琥珀描边（琥珀=油/木头的旧痕，不是装饰光）
func _build_codex_plaque() -> void:
	if get_node_or_null("CodexPlaque") != null:
		return
	var plaque := Button.new()
	plaque.name = "CodexPlaque"
	plaque.text = "菌\n志"
	plaque.flat = true
	plaque.custom_minimum_size = Vector2(64, 96)
	plaque.position = Vector2(1184, 240)
	plaque.size = Vector2(64, 96)
	plaque.add_theme_font_size_override("font_size", 16)
	plaque.add_theme_color_override("font_color", Color("#C9862E"))
	# 五态实现搬进 BtnSkin.apply_plaque（11-01 14:3x）：五态只有一份实现，
	# 别的屏要用同一种竖牌时直接复用，不会各写一遍再逐个走样。
	BtnSkin.apply_plaque(plaque, Color("#C9862E"), 16)
	plaque.pressed.connect(_open_codex.bind(""))
	add_child(plaque)


## 继续提示图标（出图，不进文案）：`assets/art/ui/motif_continue.png`
const CONTINUE_ICON := "res://assets/art/ui/motif_continue.png"
const CONTINUE_ICON_SIZE := 26.0


## 把一个 Label 变成「继续图标」：清文案 + 给尺寸 + 塞一张 TextureRect。
## 为什么不换节点类型：`continue_hint.visible` 在六处状态切换里被反复开关，
## 换类型就得把它们全部改成另一个节点名；而呼吸 tween 驱动的是 `modulate:a`，
## 只要图标是这个 Label 的子节点，视觉上就是「图在呼吸」。
func _apply_continue_icon(label: Label) -> void:
	label.text = ""
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.custom_minimum_size = Vector2(CONTINUE_ICON_SIZE, CONTINUE_ICON_SIZE)
	label.size = Vector2(CONTINUE_ICON_SIZE, CONTINUE_ICON_SIZE)
	var icon := label.get_node_or_null("Glyph") as TextureRect
	if icon == null:
		icon = TextureRect.new()
		icon.name = "Glyph"
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		label.add_child(icon)
		# 贴 Label 右缘：原来那个「▾」是 HORIZONTAL_ALIGNMENT_RIGHT；换成图之后
		# 如果只塞满整行，图标会跑到行中央，右下角那个「继续」的位置就没了。
		icon.anchor_left = 1.0
		icon.anchor_right = 1.0
		icon.offset_left = -CONTINUE_ICON_SIZE
		icon.offset_right = 0.0
		icon.offset_top = 0.0
		icon.offset_bottom = CONTINUE_ICON_SIZE
	if icon.texture == null:
		var tex := ResourceLoader.load(CONTINUE_ICON) as Texture2D
		if tex == null:
			push_warning("[剧情] 继续提示图标缺失：%s" % CONTINUE_ICON)
			return
		icon.texture = tex
	# 素材是深墨线（实测不透明像素均值 RGB≈74/82/86），直接压在深色对话框上几乎看不见；
	# 用 >1 的 modulate 把它乘到接近原来「▾」那个 #C9DBE5，不另做一张图。
	icon.modulate = Color(3.1, 3.3, 3.4, 0.92)


func _build_continue_marker() -> void:
	if get_node_or_null("ContinueMarker") != null:
		return
	var marker := Label.new()
	marker.name = "ContinueMarker"
	# 这条是死路径（正式流程用 DialoguePanel 里那个 continue_hint），
	# 但留着的代码也得按最终形态写：符号不进文案，图标出图。
	_apply_continue_icon(marker)
	marker.position = Vector2(1220, 676)
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(marker)
	var tw := create_tween().set_loops()
	tw.tween_property(marker, "modulate:a", 0.35, 0.9)
	tw.tween_property(marker, "modulate:a", 0.9, 0.9)








func _setup_layers() -> void:
	# 全屏插画层与天象层都建在代码里，插到渐变背景之后、UI 之前，避免和场景文件频繁冲突。
	art = ArtBackdrop.new()
	art.name = "ArtBackdrop"
	add_child(art)
	move_child(art, mini(2, get_child_count() - 1))
	# 旧矢量道具层（prop_*.svg）已下线：等美术新 PNG 到位再开，不再引用 SVG
	props = null
	weather = WeatherLayer.new()
	weather.name = "WeatherLayer"
	add_child(weather)
	move_child(weather, mini(4, get_child_count() - 1))


func _start_story() -> void:
	var path := GameState.script_path
	if path == "":
		path = GameState.CHAPTER1_SCRIPT if FileAccess.file_exists(GameState.CHAPTER1_SCRIPT) else GameState.SAMPLE_SCRIPT
		GameState.script_path = path
		GameState.script_id = path.get_file().get_basename()
	if not runner.start(path, GameState.node_id):
		push_error("剧本加载失败，退回标题：%s" % path)
		SceneRouter.goto_title()
		return
	_setup_codex()
	_sync_bgm_chapter()
	if GameState.trial_mode:
		_setup_trial_badge()


## 为什么接在这里：正常推进是 ChapterPoints → `SceneRouter.goto_story()` 重建剧情场景，
## Ctrl+K 跳章也是同一条路——「进新章那一刻」全工程只有这里一处，接一次就全盖上。
## 参数口径照 `audio_manager.gd` 现成签名，不另立一套：set_bgm_chapter("ch1"/"ch2"/"ch3")
## → CHAPTER_BGM_MOOD（calm / tense / warm）。
## 打一行 BGM_CHAPTER 是有意的：验收要的是「抓到当前曲目名」，不是「调用过了」。
func _sync_bgm_chapter() -> void:
	var key := "ch1"
	var sid := GameState.script_id
	if sid.begins_with("chapter"):
		key = "ch" + sid.trim_prefix("chapter")
	AudioManager.set_bgm_chapter(key)
	var pad: Dictionary = AudioManager._bgm.get("pad", {})
	print("BGM_CHAPTER script=%s key=%s mood=%s pad_track=%s" % [
		sid, key, str(AudioManager._bgm_mood), str(pad.get("track", ""))])


func _setup_trial_badge() -> void:
	var badge := Label.new()
	badge.name = "TrialBadge"
	badge.text = "体验模式 · 不计入存档"
	badge.add_theme_font_size_override("font_size", 16)
	badge.add_theme_color_override("font_color", Color("#FFD54F"))
	$TopBar.add_child(badge)


func _setup_codex() -> void:
	if runner.data == null:
		return
	codex = load("res://scenes/Codex.tscn").instantiate()
	add_child(codex)
	codex.setup(runner.data)


func _setup_hud_extras() -> void:
	_codex_btn = Button.new()
	_codex_btn.name = "CodexBtn"
	_codex_btn.text = "图鉴"
	_codex_btn.custom_minimum_size = Vector2(88, 40)
	_codex_btn.add_theme_font_size_override("font_size", 16)
	_codex_btn.pressed.connect(_open_codex.bind(""))
	$TopBar.add_child(_codex_btn)
	BtnSkin.apply(_codex_btn, "slim")

	_card_chip = Button.new()
	_card_chip.name = "ScienceCardChip"
	_card_chip.custom_minimum_size = Vector2(150, 34)
	_card_chip.add_theme_font_size_override("font_size", 16)
	_card_chip.visible = false
	_card_chip.pressed.connect(_on_card_chip_pressed)
	$DialoguePanel/VBox/SpeakerRow.add_child(_card_chip)
	# 有載体的行内小牌：木牌档（五态齐），跟对话页的木牌世界同一套材质
	BtnSkin.apply_plaque(_card_chip, Color("#C9862E"), 16)

	_auto_btn = Button.new()
	_auto_btn.name = "AutoBtn"
	_auto_btn.text = "自动"
	_auto_btn.toggle_mode = true
	_auto_btn.custom_minimum_size = Vector2(80, 40)
	_auto_btn.add_theme_font_size_override("font_size", 16)
	_auto_btn.tooltip_text = "自动播放（Tab 切换，按住 Ctrl 快进）"
	_auto_btn.toggled.connect(_on_auto_toggled)
	$TopBar.add_child(_auto_btn)
	BtnSkin.apply(_auto_btn, "slim")


# ---------- 立绘舞台（UI v3：右侧真立绘，无卡片、无底座） ----------
## 说话人淡入 0.15s、用 talk 姿态；非说话人在场压暗到 0.45 并缩小 4%；旁白/系统不显示立绘。
## （左中心 360 / 右中心 1500 屏幕像素 → 240 / 1000 逻辑）、脚底压进字幕带 120、
## 脚下叠 40px 暗角渐变让脚「沉进去」；现实线（scene_kind=reality）不挂菌立绘。
const STAGE_IDS := ["dingding", "shuangqi", "ani", "daae", "patrol"]
const STAGE_W := 360.0
const STAGE_H := 547.0
const STAGE_CENTER_L := 240.0
const STAGE_CENTER_R := 1000.0
const STAGE_FOOT_Y := 640.0             # 字幕带顶 520 + 120
const STAGE_CHOICE_PULL := 40.0         # 选项纵列出现时右槽再往里收 40 逻辑（≈60 屏幕px）
## 非说话者：**不动 alpha**，改成压明度 + 略降饱和（观感是「在场但没在说话」，轮廓保持实心）。
## 旧值是 alpha 0.82（注释还写着「再乘 0.55 → 净 0.45」，注释和值自相矛盾），
## 实机看是半透明叠加——能透过身体看见后面的桥和倒影，像双重曝光。剧情向作品里
## 这个距离感该用光来表达，不该用透明度。
const STAGE_DIM_TINT := Color(0.46, 0.48, 0.56, 1.0)
const STAGE_FADE := 0.15
const STAGE_SHRINK := 0.96

var _stage_layer: Control
var _stands: Dictionary = {}
var _stage: Array[String] = []


func _setup_portrait_art() -> void:
	_stage_layer = Control.new()
	_stage_layer.name = "PortraitStage"
	_stage_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stage_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_stage_layer)
	var dlg := get_node_or_null("DialoguePanel")
	if dlg != null:
		move_child(_stage_layer, dlg.get_index())


## 每个角色可用的姿态图：优先用 _trim/ 里去过透明留白的版本（脚底能贴住容器底），
## 没有就用原图。丁丁用成品名，其余用 wip_*_pose_*_alpha（抠图版）。
## static：SelfTest 的说话人覆盖率断言要直接调它验证「每个舞台槽真有图可载」，
## 走脚本类调用就不能再复制一份路径拼法（复制=两处漂移，正是这次漏图 83 句的病根）。
static func _poses_for(id: String) -> Dictionary:
	var base := "res://assets/art/characters/"
	var out := {}
	var stems := {}
	if id == "dingding":
		stems = {"idle": "dingding_idle", "talk": "dingding_talk", "command": "dingding_command"}
	elif id == "patrol":
		# 巡逻队：群像剪影，一张就够（不演表情，只表态「有人在」）
		stems = {"idle": "patrol_group_alpha", "talk": "patrol_group_alpha"}
	else:
		for pose in ["idle", "talk", "command"]:
			stems[pose] = "wip_%s_pose_%s_v1_alpha" % [id, pose]
	for pose in stems.keys():
		var stem: String = stems[pose]
		var trim := "%s_trim/%s.png" % [base, stem]
		var plain := base + stem + ".png"
		if ResourceLoader.exists(trim):
			out[pose] = trim
		elif ResourceLoader.exists(plain):
			out[pose] = plain
	if out.is_empty():
		var fallback := base + id + ".png"
		if ResourceLoader.exists(fallback):
			out["idle"] = fallback
	return out


func _stand_for(id: String) -> CharacterStand:
	if _stands.has(id) and is_instance_valid(_stands[id]):
		return _stands[id]
	var stand := CharacterStand.new()
	stand.name = "Stand_" + id
	var poses := _poses_for(id)
	# 宽度按图片真实比例算，让 TextureRect 正好铺满容器 —— 否则 KEEP_ASPECT 会按宽留边，身高就不是 547
	var aspect := 0.62
	for key in ["idle", "talk"]:
		var p := str(poses.get(key, ""))
		if p != "" and ResourceLoader.exists(p):
			var tex := load(p) as Texture2D
			if tex != null and tex.get_height() > 0:
				aspect = float(tex.get_width()) / float(tex.get_height())
				break
	stand.size = Vector2(STAGE_H * aspect, STAGE_H)
	stand.pivot_offset = Vector2(stand.size.x * 0.5, STAGE_H)
	_stage_layer.add_child(stand)
	stand.setup(id, poses)
	stand.bleed(80.0)
	stand.modulate.a = 0.0
	stand.add_child(_foot_scrim(stand.size.x))
	_stands[id] = stand
	return stand


## 每换一个节点刷新一次舞台：谁在台上、谁在说话、当前是什么线（micro / reality）
func _update_portraits(node: Dictionary) -> void:
	if _stage_layer == null:
		return
	# 现实线不挂菌角色立绘（数据判定 scene_kind，不靠比较底图路径）
	if str(node.get("scene_kind", "")) == "reality":
		_clear_stage()
		return
	var speaker_id := str(node.get("speaker_id", ""))
	if PORTRAIT_ALIAS.has(speaker_id):
		speaker_id = str(PORTRAIT_ALIAS[speaker_id])
	if not STAGE_IDS.has(speaker_id):
		_clear_stage()
		return
	# 双人同台是设计（最多两个槽，旧的从左位退场）。**这里不动 alpha**——
	# 之前非说话者乘 alpha，实机看是「真透明」：能透过身体看见桥和倒影，像双重曝光。
	# 现在非说话者保持不透明、只压明度 + 略降饱和（见 STAGE_DIM_TINT）。
	# 上一轮按「彻底清空」改过，被撤回——那会把同台调度一起拆掉。
	if _stage.has(speaker_id):
		_stage.erase(speaker_id)
	_stage.append(speaker_id)
	while _stage.size() > 2:
		_remove_stand(str(_stage.pop_front()))
	_refresh_stage(speaker_id, str(node.get("pose", "")), bool(node.get("speech_run_start", true)))


func _refresh_stage(speaker_id: String, pose: String = "talk", run_start: bool = true) -> void:
	var pull := STAGE_CHOICE_PULL if _has_visible_choices() else 0.0
	for i in _stage.size():
		var id: String = _stage[i]
		var stand := _stand_for(id)
		var right := i == _stage.size() - 1 and _stage.size() > 1 or _stage.size() == 1
		var center := (STAGE_CENTER_R - pull) if right else STAGE_CENTER_L
		stand.position = Vector2(center - stand.size.x * 0.5, STAGE_FOOT_Y - STAGE_H)
		var speaking := id == speaker_id
		stand.set_speaking(speaking)
		if speaking and pose != "":
			stand.set_pose(pose)
		# 压明度不压透明度：非说话者仍是实心剪影，只是暗下去（alpha 永远 1.0）
		var target_mod := Color(1, 1, 1, 1) if speaking else STAGE_DIM_TINT
		var target_scale := Vector2.ONE if speaking else Vector2(STAGE_SHRINK, STAGE_SHRINK)
		# 只有「刚上台」的角色才淡入（alpha 0 → 1）；已在台上的角色直接切明度，避免每句闪一下
		if stand.modulate.a < 0.99:
			stand.modulate = Color(target_mod.r, target_mod.g, target_mod.b, 0.0)
			var tw := create_tween()
			tw.set_parallel(true)
			tw.tween_property(stand, "modulate", target_mod, STAGE_FADE)
			tw.tween_property(stand, "scale", target_scale, STAGE_FADE)
		else:
			stand.modulate = target_mod
			stand.scale = target_scale


## 脚下垫了一块板，跟「不许有底座」的规范冲突。现在改成逐像素生成：纵向越往下越深，
## 横向也做边缘衰减，四边都不留可见直线。另外不再用 GradientTexture2D——
## GL Compatibility 下它拿不到图像、会整块画成实色（Credits 石碑栽过一次）。
func _foot_scrim(stand_w: float) -> TextureRect:
	const W := 96
	const H := 48
	var img := Image.create(W, H, false, Image.FORMAT_RGBA8)
	for y in H:
		var v := float(y) / float(H - 1)
		var depth := pow(v, 1.7)
		for x in W:
			var u := (float(x) / float(W - 1)) * 2.0 - 1.0
			var side := 1.0 - pow(absf(u), 2.6)
			var a := 0.42 * depth * side
			img.set_pixel(x, y, Color(0.02, 0.03, 0.05, a))
	var rect := TextureRect.new()
	rect.name = "FootScrim"
	rect.texture = ImageTexture.create_from_image(img)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.position = Vector2(-40.0, STAGE_H - 52.0)
	rect.size = Vector2(stand_w + 80.0, 52.0)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return rect


func _has_visible_choices() -> bool:
	var box := get_node_or_null("Choices")
	if box == null:
		box = self.get_node_or_null("DialoguePanel/VBox/Choices")
	if box == null:
		return false
	return (box as Control).visible and box.get_child_count() > 0


func _clear_stage() -> void:
	for id in _stage:
		_remove_stand(id)
	_stage.clear()


## 淡出后释放一个立绘节点（换人、清场、退场共用一条路径，避免各处写法不一）
func _remove_stand(id: String) -> void:
	var stand: Control = _stands.get(id)
	_stands.erase(id)
	if stand == null or not is_instance_valid(stand):
		return
	if stand.has_method("set_speaking"):
		stand.set_speaking(false)
	var tw := create_tween()
	tw.tween_property(stand, "modulate:a", 0.0, STAGE_FADE)
	tw.tween_callback(stand.queue_free)


func _open_codex(card_id: String) -> void:
	if codex == null:
		return
	codex.open(card_id)


func _on_card_chip_pressed() -> void:
	_open_codex(_current_card)


# ---------- runner 信号 ----------

func _on_node_started(_node_id: String, node: Dictionary) -> void:
	_clear_choices()
	_clear_interaction()
	_node_data = node
	_pending_choices = []
	_choices_visible = false
	continue_hint.visible = false

	var side := str(node.get("side", ""))
	if side != "":
		_current_side = side
	if node.has("scene"):
		_current_scene = str(node["scene"])
		_current_side = "micro" if _current_scene.begins_with("micro") else "reality"
	# 无 scene 的节点沿流继承上一屏；但如果本次会话还没有过 scene（例如从章节中段读档进来），
	# 不能退回现实线默认图 —— 否则会出现「现实公寓里站着菌民」的画面（11-01 实拍撞到过）。
	if _current_scene == "":
		_current_scene = "micro_ferment"
		_current_side = "micro"
	_apply_side(_current_side)
	# 天象派生底图接管（只接同机位那几张：oil_rain / rain_stop；其余沿用 scene 映射）
	art.show_scene(_current_scene, _current_side, str(node.get("weather", "calm")))
	weather.set_mode(str(node.get("weather", "calm")))
	AudioManager.set_weather(str(node.get("weather", "calm")))
	_sync_weather_intensity()
	_apply_weather_mood()
	if props != null:
		props.apply_weather(weather.mode)
	_apply_card_chip(node)

	var speaker := str(node.get("speaker", ""))
	# 已知角色但美术图还没到（如巡逻队群像未交）时，不让玩家看到「有人说话、画面没人」：
	# 名字前加「画外 · 」，读起来是画外的声音，而不是漏图。图一到自动恢复正常名字。
	var sid := str(node.get("speaker_id", ""))
	if PORTRAIT_ALIAS.has(sid):
		sid = str(PORTRAIT_ALIAS[sid])
	if STAGE_IDS.has(sid) and _poses_for(sid).is_empty() and speaker != "":
		speaker = "画外 · " + speaker
	speaker_label.text = speaker
	speaker_label.visible = speaker != ""
	speaker_label.add_theme_color_override("font_color", _speaker_color(node))
	var tags := _join_tags(node.get("tags", []))
	tag_label.text = tags
	tag_label.visible = tags != ""
	speaker_row.visible = speaker != "" or tags != ""
	# 立绘放在说话人标签之后刷新：标签与「亮着的那位」永远同一帧一致，不允许落后一个节点
	_apply_portrait_art(node)

	if GameState.chapter_title == "" and runner.data != null:
		GameState.chapter_title = runner.data.title
	chapter_label.text = _chapter_text()

	text_label.chars_per_second = float(node.get("typing_speed", 30.0)) * GameState.text_speed_multiplier()
	text_label.play(str(node.get("text", "")))
	# 配音：有配音的节点才出声，没配音的静默（play_voice_node 内部已判空，返回 bool 表示有没有真播）
	AudioManager.play_voice_node(_node_id)
	GameState.save_game()
	_check_trial_end(_node_id)
	_trial_log("node", _node_id)
	if GameState.trial_mode and _node_id == str(GameState.trial_cfg.get("gameplay_return_override", "")):
		_trial_log("feedback", _node_id)


## 体验包计时埋点：TRIAL_T=<阶段>=<毫秒>
## 阶段：first_input（首操作，门槛 20s）/ first_feed（首次投放反馈，45s）/ recite_done（复述完成，90s）
const TRIAL_STAGE_MAP := {
	"op": "first_input",
	"feedback": "first_feed",
	"recap": "recite_done",
}


func _trial_log(event: String, node_id: String = "") -> void:
	if not GameState.trial_mode:
		return
	if not TRIAL_STAGE_MAP.has(event):
		return
	var stage := str(TRIAL_STAGE_MAP[event])
	# 去重状态挂在 GameState：进玩法再回剧情时 Story 会重建，挂在场景上会重复打点
	if GameState.trial_marks.has(stage):
		return
	GameState.trial_marks[stage] = true
	var elapsed_ms := Time.get_ticks_msec() - GameState.trial_started_ms
	print("TRIAL_T=%s=%d NODE=%s" % [stage, elapsed_ms, node_id])


## 体验模式收尾：到终点节点 → 弹 S5 科普卡 → 关掉回标题
func _check_trial_end(node_id: String) -> void:
	if not GameState.trial_mode:
		return
	var end_node := str(GameState.trial_cfg.get("end_node", ""))
	if end_node == "" or node_id != end_node:
		return
	_trial_log("recap", node_id)
	var card_id := str(GameState.trial_cfg.get("end_card", ""))
	if card_id != "":
		GameState.unlock_card(card_id)
	if codex != null:
		codex.open(card_id)
		codex.closed.connect(_on_trial_card_closed)


func _on_trial_card_closed() -> void:
	GameState.unlock_achievement("trial_done")
	GameState.end_trial()
	SceneRouter.goto_title()


func _on_choices_ready(choices: Array) -> void:
	_trial_log("op", runner.current_id if runner != null else "")
	# action 节点由互动组件接管，fallback_choices 只在组件数据缺失时才当降级方案
	if _action_component_available():
		_pending_choices = []
		return
	_pending_choices = choices
	if not text_label.is_typing():
		_show_choices()


func _on_action_requested(action: String, payload: Dictionary) -> void:
	match action:
		DialogueData.ACTION_GAMEPLAY:
			var return_node := str(payload.get("return_node", ""))
			if return_node == "":
				return_node = DialogueData.resolve_return_node(_node_data)
			if GameState.trial_mode and GameState.trial_cfg.has("gameplay_return_override"):
				return_node = str(GameState.trial_cfg["gameplay_return_override"])
			GameState.pending_return_node = return_node
			GameState.save_game()
			SceneRouter.goto_gameplay(str(payload.get("gameplay_id", "")))
		DialogueData.ACTION_ENDING:
			GameState.pending_ending_id = str(payload.get("ending_id", ""))
			GameState.save_game()
			# 第三章（ch3_*）先播 P3 洪水过场再进 Ending，见 _goto_ending_via_cutscene()
			_goto_ending_via_cutscene()
		DialogueData.ACTION_SCENE:
			GameState.save_game()
			SceneRouter.goto_scene(str(payload.get("path", "")))
		DialogueData.ACTION_CHAPTER_GATE:
			# 章末闸门：自身没有副作用，按 next 继续（策划用它给章末留一个停顿）
			var gate_next := str(payload.get("next", ""))
			GameState.save_game()
			if gate_next != "":
				runner.go_to(gate_next)
			else:
				_goto_ending_via_cutscene()
		DialogueData.ACTION_FINAL_END:
			# 终章分叉：按 flood_builder.endings.rules 顺序短路（selfheal 排最前 = 用了外援就拿不到自愈）
			GameState.save_game()
			var branches: Variant = payload.get("branches", {})
			var target := ""
			if typeof(branches) == TYPE_DICTIONARY:
				target = str((branches as Dictionary).get(_resolve_ch3_branch(), ""))
				if target == "" and not (branches as Dictionary).is_empty():
					target = str((branches as Dictionary).values()[0])
			if target != "":
				runner.go_to(target)
			else:
				push_warning("[剧情] final_end 没有可用分支，进入结尾")
				_goto_ending_via_cutscene()
		_:
			push_warning("[剧情] 未知动作：%s" % action)


## 终章落在哪个结局：读 flood_builder.endings.rules（顺序短路），值取 GameState 的三个键
func _resolve_ch3_branch() -> String:
	const PATH := "res://data/flood_builder.json"
	if FileAccess.file_exists(PATH):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if typeof(parsed) == TYPE_DICTIONARY:
			var resolved := FloodRecoveryModel.resolve_ending(
				parsed,
				float(GameState.stats.get("diversity", 0.0)),
				float(GameState.stats.get("recovery", 0.0)),
				bool(GameState.flags.get("used_probiotic", false)))
			if resolved != "":
				return resolved
	return str(GameState.flags.get("ch3_branch", ""))


func _on_script_finished() -> void:
	push_warning("[剧情] 剧本无后续节点，进入结尾")
	_goto_ending_via_cutscene()


## 第三幕出口：三个结局先播 P3 洪水过场，再进 Ending（动效师清单
## `docs/tech/过场接线-乙方案-给工程师-v1.md` §6）。
##
## 判据必须是 `begins_with("ch3_")`，**不许简化成「有 id 就走」**：
## `pending_ending_id` 在 ACTION_ENDING 之外也会残留上一章的值（比如章末卡后的 ch2_end），
## 某个兜底分支带着脏 id 走这里，就会把玩家送进一段不属于他的洪水。
## 第一/二章章末不走这里——它们走章末卡 → P1/P2 过场（`ending.gd::_advance_chapter`）。
## CutP3Flood.tscn 自己的 next_path 已是 Ending.tscn、next_chapter_data 故意留空，这里不补写。
func _goto_ending_via_cutscene() -> void:
	if GameState.pending_ending_id.begins_with("ch3_"):
		SceneRouter.goto_scene("res://scenes/cutscene/CutP3Flood.tscn")
	else:
		SceneRouter.goto_ending()


## Ctrl+K「跳过章节」：不管当前停在哪一句，直接落到下一章脚本的第一节点。
## 走 SceneRouter.goto_story() 重建剧情场景，而不是原地换剧本——原地换会留下上一章的
## 立绘/天气/选项层，演示时反而更像卡了。末章按下去直接进结局。
##
## 11-01 18:2x 修：原来手搓 `script_path / script_id / node_id` 再 save_game()，
## 漏掉了 `GameState.start_chapter()` 里的跨章结转与第三章洪水初始化，而且没有
## 「切完真的到了新章节」的自证。改成走官方 API，并且**切完回读一次实况**打印出来，
## 这样日志里能直接看出「到底跳没跳」。
const CHAPTER_SCRIPTS := [
	"res://data/chapter1.json",
	"res://data/chapter2.json",
	"res://data/chapter3.json",
]


## 上一版结尾走 `SceneRouter.goto_story()`，而 SceneRouter 在 busy 时**不切场景、只排队**
## （`_pending_path`），排队后未必有下一次转场来兑现——表现就是「按了像没按」，连按几次
## 都留在第一章。跳章是演示用的强制操作，不能受转场队列摆布：
##   · 直接 `change_scene_to_file`，不走队列；
##   · 切之前先闪一行「→ 第二章」，让人**看得见确实跳了**，而不是靠猜画面像不像。
func _skip_chapter() -> void:
	var cur := GameState.script_path
	var cur_file := cur.get_file()
	var idx := -1
	for i in CHAPTER_SCRIPTS.size():
		if cur_file == str(CHAPTER_SCRIPTS[i]).get_file():
			idx = i
			break
	print("SKIP_CHAPTER hit cur=%s idx=%d" % [cur, idx])
	if idx < 0:
		push_warning("[剧情] Ctrl+K：当前剧本不在章节表里（%s），忽略" % cur)
		_flash_banner("无法跳章：当前剧本不在章节表")
		return
	if idx + 1 >= CHAPTER_SCRIPTS.size():
		print("SKIP_CHAPTER from=%s to=ending" % cur_file)
		_flash_banner("→ 结局")
		await get_tree().create_timer(0.7).timeout
		GameState.save_game()
		SceneRouter.busy = false
		get_tree().change_scene_to_file("res://scenes/Ending.tscn")
		return
	var nxt: String = CHAPTER_SCRIPTS[idx + 1]
	if not GameState.start_chapter(nxt):
		push_warning("[剧情] Ctrl+K：章节切换失败 %s" % nxt)
		_flash_banner("跳章失败：%s" % nxt)
		return
	print("SKIP_CHAPTER from=%s to=%s after_path=%s node=%s" % [
		cur_file, nxt.get_file(), GameState.script_path, GameState.node_id])
	var num := idx + 2
	_flash_banner("→ 第 %s 章" % ["一", "二", "三"][mini(num - 1, 2)])
	await get_tree().create_timer(0.7).timeout
	# 清掉可能的黑幕与排队，避免换了场景还被 veil 挡着 / 被残留队列再切一次
	SceneRouter.busy = false
	get_tree().change_scene_to_file("res://scenes/Story.tscn")


## 跳章时在屏幕正中闪一行字，0.7 秒后随场景一起销毁。
## 它存在的意义是「可见」：没有它，跳了和没跳在画面上分不出来。
func _flash_banner(text: String) -> void:
	var layer := CanvasLayer.new()
	layer.name = "SkipBanner"
	layer.layer = 120
	add_child(layer)
	var lb := Label.new()
	lb.text = text
	lb.add_theme_font_size_override("font_size", 40)
	lb.add_theme_color_override("font_color", Color("#FFE9B8"))
	lb.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.95))
	lb.add_theme_constant_override("shadow_offset_x", 0)
	lb.add_theme_constant_override("shadow_offset_y", 3)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lb.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	lb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(lb)


# ---------- 打字机 / 选项 ----------

func _on_typing_finished() -> void:
	if _maybe_spawn_interaction():
		return
	if not _pending_choices.is_empty():
		_show_choices()
	else:
		continue_hint.visible = true


## 节点带 hotspots / link_match / drag_drop 时先弹互动层，解完才放行
func _maybe_spawn_interaction() -> bool:
	if _node_data.is_empty():
		return false
	# v2.1 契约：action: match / hotspot + 顶层 matches/hotspots 段，先适配成组件
	var action_panel := _build_action_panel()
	if action_panel != null:
		_interaction = action_panel
		_interaction_active = true
		continue_hint.visible = false
		_trial_log("op", runner.current_id if runner != null else "")
		return true
	var panel: Control = null
	if _node_data.has("hotspots"):
		var layer := HotspotLayer.new()
		add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.z_index = 5
		layer.setup(_node_data["hotspots"])
		layer.all_required_clicked.connect(_on_interaction_solved)
		panel = layer
	elif _node_data.has("link_match"):
		var link := LinkMatchPanel.new()
		add_child(link)
		link.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		link.z_index = 5
		link.setup(_node_data["link_match"])
		link.solved.connect(_on_interaction_solved)
		panel = link
	elif _node_data.has("drag_drop"):
		var drag := DragDropPanel.new()
		add_child(drag)
		drag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		drag.z_index = 5
		drag.setup(_node_data["drag_drop"])
		drag.solved.connect(_on_interaction_solved)
		panel = drag
	elif _node_data.has("evidence"):
		# 证据推理类：挑出能支持结论的证据（相关性 ≠ 因果）
		var evidence := EvidencePanel.new()
		add_child(evidence)
		evidence.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		evidence.z_index = 5
		evidence.setup(_node_data["evidence"])
		evidence.solved.connect(_on_evidence_solved.bind(str((_node_data["evidence"] as Dictionary).get("on_done", ""))))
		panel = evidence
	if panel == null:
		return false
	_interaction = panel
	_interaction_active = true
	continue_hint.visible = false
	_trial_log("op", runner.current_id if runner != null else "")
	return true


## 证据推理：记下选错次数（章末复盘会用到），再按 on_done 推进
func _on_evidence_solved(wrong_attempts: int, card_id: String, target_node: String = "") -> void:
	_record_evidence(wrong_attempts, card_id)
	_on_interaction_solved(target_node)


## 证据推理（action: evidence 契约版）：段里没写 on_done 时回落到节点 next / 首个 fallback
func _on_evidence_action_solved(wrong_attempts: int, card_id: String, spec: Dictionary) -> void:
	_record_evidence(wrong_attempts, card_id)
	var target := str(spec.get("on_done", ""))
	if target == "":
		target = str(_node_data.get("next", ""))
	if target == "":
		var fallbacks: Variant = _node_data.get("fallback_choices", [])
		if typeof(fallbacks) == TYPE_ARRAY and not (fallbacks as Array).is_empty():
			target = str(((fallbacks as Array)[0] as Dictionary).get("next", ""))
	_on_interaction_solved(target)


func _record_evidence(wrong_attempts: int, card_id: String) -> void:
	GameState.flags["last_evidence"] = {"wrong": wrong_attempts, "card": card_id}
	if wrong_attempts > 0:
		GameState.log_mistake("evidence_wrong", "选错 %d 次（%s）" % [wrong_attempts, card_id])


func _on_interaction_solved(target_node: String = "") -> void:
	_interaction_active = false
	if _node_data.has("link_match") or str(_node_data.get("action", "")) == DialogueData.ACTION_MATCH:
		GameState.unlock_achievement("chain_master")
	if _interaction != null:
		_interaction.queue_free()
		_interaction = null
	# action 节点的落点写在 matches/hotspots 段的 on_done 上，解完直接前进
	if target_node != "":
		_pending_choices = []
		runner.go_to(target_node)
		return
	# 兼容垫：老式节点字段互动解完回原链路（有分支就弹分支）
	if not _pending_choices.is_empty():
		_show_choices()
	else:
		continue_hint.visible = true


## action 契约 → 互动组件。数据不成立时返回 null，调用方退回 fallback_choices。
func _build_action_panel() -> Control:
	if runner == null or runner.data == null:
		return null
	var action := str(_node_data.get("action", ""))
	if action == DialogueData.ACTION_MATCH:
		var link_data := ActionAdapter.match_to_link_data(_action_spec("matches", "match_id"))
		if link_data.is_empty():
			return null
		var link := LinkMatchPanel.new()
		add_child(link)
		link.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		link.z_index = 5
		link.setup(link_data)
		link.solved.connect(_on_interaction_solved.bind(str(link_data.get("on_done", ""))))
		return link
	if action == DialogueData.ACTION_HOTSPOT:
		var layer_data := ActionAdapter.hotspot_to_layer_data(_action_spec("hotspots", "hotspot_id"))
		if layer_data.is_empty():
			return null
		var layer := HotspotLayer.new()
		add_child(layer)
		layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		layer.z_index = 5
		layer.setup(layer_data["spots"])
		layer.all_required_clicked.connect(_on_interaction_solved.bind(str(layer_data.get("on_done", ""))))
		return layer
	if DialogueData.ACTION_DROP_SECTIONS.has(action):
		var drop_spec: Dictionary = DialogueData.ACTION_DROP_SECTIONS[action]
		var drag_spec := _action_spec(str(drop_spec["section"]), str(drop_spec["id_field"]))
		if drag_spec.is_empty():
			return null
		var drag_panel := DragDropPanel.new()
		add_child(drag_panel)
		drag_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		drag_panel.z_index = 5
		drag_panel.setup(drag_spec)
		drag_panel.solved.connect(_on_interaction_solved.bind(str(drag_spec.get("on_done", ""))))
		return drag_panel
	if action == DialogueData.ACTION_EVIDENCE:
		var evidence_spec := _action_spec("evidence", "evidence_id")
		if evidence_spec.is_empty():
			return null
		var evidence_panel := EvidencePanel.new()
		add_child(evidence_panel)
		evidence_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		evidence_panel.z_index = 5
		evidence_panel.setup(evidence_spec)
		evidence_panel.solved.connect(_on_evidence_action_solved.bind(evidence_spec))
		return evidence_panel
	return null


## 取节点指向的 matches/hotspots 规格；缺 id 或段里没有就返回空字典
func _action_spec(section: String, id_field: String) -> Dictionary:
	if runner == null or runner.data == null:
		return {}
	var spec_id := str(_node_data.get(id_field, ""))
	if spec_id == "":
		return {}
	var value: Variant = runner.data.get_interaction_section(section).get(spec_id, {})
	return value if typeof(value) == TYPE_DICTIONARY else {}


## 当前节点能否用组件接管（决定 fallback_choices 要不要显示）
func _action_component_available() -> bool:
	if _node_data.is_empty():
		return false
	match str(_node_data.get("action", "")):
		DialogueData.ACTION_MATCH:
			return not ActionAdapter.match_to_link_data(_action_spec("matches", "match_id")).is_empty()
		DialogueData.ACTION_HOTSPOT:
			return not ActionAdapter.hotspot_to_layer_data(_action_spec("hotspots", "hotspot_id")).is_empty()
		DialogueData.ACTION_EVIDENCE:
			return not _action_spec("evidence", "evidence_id").is_empty()
		DialogueData.ACTION_DROP, DialogueData.ACTION_DRAG_DROP:
			var drop_spec: Dictionary = DialogueData.ACTION_DROP_SECTIONS[str(_node_data.get("action", ""))]
			return not _action_spec(str(drop_spec["section"]), str(drop_spec["id_field"])).is_empty()
	return false


func _clear_interaction() -> void:
	if _interaction != null:
		_interaction.queue_free()
		_interaction = null
	_interaction_active = false


func _show_choices() -> void:
	if _pending_choices.is_empty():
		return
	_clear_choices()
	_choices_visible = true
	continue_hint.visible = false
	for i in _pending_choices.size():
		var choice: Dictionary = _pending_choices[i]
		var btn := Button.new()
		# Disco Elysium 口径：编号行，不做卡片；hover 时左侧插 2px 竖线
		btn.text = "%02d   %s" % [i + 1, str(choice.get("text", "…"))]
		btn.alignment = HORIZONTAL_ALIGNMENT_RIGHT
		# 长文案必须换行：不换行会让按钮最小宽度撑到视口外（BUG-2026-1101-01）
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.custom_minimum_size = Vector2(0, 48)
		btn.size_flags_horizontal = Control.SIZE_FILL
		btn.add_theme_font_size_override("font_size", 22)
		btn.add_theme_color_override("font_color", Color("#ECEFF1"))
		btn.add_theme_color_override("font_hover_color", Color("#FFFFFF"))
		btn.add_theme_stylebox_override("normal", _choice_style(false, false))
		btn.add_theme_stylebox_override("hover", _choice_style(true, false))
		btn.add_theme_stylebox_override("pressed", _choice_style(true, true))
		btn.add_theme_stylebox_override("focus", _choice_style(false, false, true))
		btn.pressed.connect(_on_choice_pressed.bind(i))
		choices_box.add_child(btn)
	choices_box.visible = true


## 选项行样式：无圆角、底 1px 细线；hover 左插 2px 青绿竖线（颜色只表态）
func _choice_style(hover: bool, pressed: bool, focus: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.05 if hover else 0.0)
	sb.border_width_bottom = 1
	sb.border_color = Color("#24365C")
	sb.set_corner_radius_all(0)
	sb.content_margin_left = 16.0
	sb.content_margin_right = 12.0
	sb.content_margin_top = 8.0
	sb.content_margin_bottom = 8.0
	if hover or pressed:
		sb.border_width_left = 2
		sb.border_color = Color("#FFD54F") if focus else Color("#B8E62E")
		# 悬停整行右移 6px（用右侧内边距做位移，行框不跳）
		sb.content_margin_right = 6.0
	if focus:
		sb.border_width_left = 2
		sb.border_color = Color("#FFD54F")
	return sb


func _on_choice_pressed(index: int) -> void:
	if not _choices_visible:
		return
	_choices_visible = false
	_clear_choices()
	runner.choose(index)


func _clear_choices() -> void:
	for child in choices_box.get_children():
		child.queue_free()
	choices_box.visible = false


# ---------- 输入 ----------

func _on_auto_toggled(pressed: bool) -> void:
	_auto_mode = pressed
	_auto_timer = 0.0


func _process(delta: float) -> void:
	if _choices_visible or SceneRouter.busy or _interaction_active:
		return
	# 按住 Ctrl 快进：立刻补完打字、快速推进（遇到分支自动停）
	if Input.is_key_pressed(KEY_CTRL):
		if text_label.is_typing():
			text_label.finish()
			return
		_skip_timer += delta
		if _skip_timer >= 0.08:
			_skip_timer = 0.0
			runner.advance()
		return
	if not _auto_mode:
		return
	if text_label.is_typing():
		return
	_auto_timer += delta
	if _auto_timer >= 1.4:
		_auto_timer = 0.0
		AudioManager.play_sfx("page")   # 翻页：纤维摩擦两瓣（掀 → 落），必须压在 advance 之前
		runner.advance()


## 11-01 18:2x 修：改走 `_unhandled_key_input`——`_unhandled_input` 排在 `_shortcut_input`
## 同时认 `physical_keycode`：中文输入法开着时 `keycode` 有概率不是 KEY_K。
func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var sk := event as InputEventKey
	if not sk.pressed or sk.echo:
		return
	if not (sk.ctrl_pressed or sk.meta_pressed):
		return
	if sk.keycode != KEY_K and sk.physical_keycode != KEY_K:
		return
	if SceneRouter.busy:
		return
	get_viewport().set_input_as_handled()
	print("SKIP_CHAPTER key accepted keycode=%d phys=%d" % [sk.keycode, sk.physical_keycode])
	_skip_chapter()


func _unhandled_input(event: InputEvent) -> void:
	if SceneRouter.busy or _choices_visible or _interaction_active:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and key.keycode == KEY_TAB:
			_on_auto_toggled(not _auto_mode)
			if _auto_btn != null:
				_auto_btn.set_pressed_no_signal(_auto_mode)
			get_viewport().set_input_as_handled()
			return
	var advance_pressed := event.is_action_pressed("ui_accept")
	var clicked := false
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		clicked = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
	if not (advance_pressed or clicked):
		return
	get_viewport().set_input_as_handled()
	if text_label.is_typing():
		text_label.finish()
	else:
		AudioManager.play_sfx("page")   # 翻页音在 runner.advance() 之前；不在 is_typing() 之前，免得「补完打字」也响一声
		runner.advance()


# ---------- 表现 ----------

func _apply_side(side: String) -> void:
	var is_micro := side != "reality"
	bg_micro.visible = is_micro
	bg_reality.visible = not is_micro
	portrait_icon_micro.visible = is_micro
	portrait_icon_player.visible = not is_micro
	portrait_label.text = "菌城" if is_micro else "你"
	portrait_label.add_theme_color_override(
		"font_color",
		Palette.MICRO_NEUTRAL if is_micro else Palette.REALITY_ACCENT
	)


func _refresh_stats() -> void:
	if stats_label != null:
		stats_label.text = GameState.stats_bbcode()


func _join_tags(tags: Variant) -> String:
	if typeof(tags) != TYPE_ARRAY:
		return ""
	var parts: PackedStringArray = []
	for t in tags:
		parts.append(str(t))
	return "  ".join(parts)


## 立绘文件名别名：数据里的 speaker_id 与美术文件命名不一致时在这里映射（diai 是历史拼错，统一到 daae）
## 数据里实际拼的是 daai（达埃 36 句），diai 是历史拼法，两个都认——
## 认错一个别名的代价是 36 句「有人在说话但画面没人」，而且不会报错。
const PORTRAIT_ALIAS := {"diai": "daae", "daai": "daae"}

## 天象 → 后处理氛围（美术给的表，art-style.md §10）
const WEATHER_MOOD := {
	"calm": {"vignette": 0.30, "tint": "#1B2A4A"},
	"oil_rain": {"vignette": 0.45, "tint": "#8A5A1E"},
	"flood": {"vignette": 0.50, "tint": "#0E1626"},
	"eternal_night": {"vignette": 0.40, "tint": "#141A22"},
	"acid_rain": {"vignette": 0.42, "tint": "#2A3A1E"},
	"quake": {"vignette": 0.45, "tint": "#4A2A10"},
}


## 立绘：交给右侧舞台（_update_portraits）；旧的卡片/图标路径不再使用
func _apply_portrait_art(node: Dictionary) -> void:
	_update_portraits(node)


## 天象强度与生态量联动：洪水水位 ∝ 屏障反比，油雨密度 ∝ 平衡反比
func _sync_weather_intensity() -> void:
	if weather == null:
		return
	match weather.mode:
		"flood":
			weather.set_intensity_from_stat("barrier", GameState.get_stat("barrier"))
		"oil_rain", "acid_rain", "eternal_night":
			weather.set_intensity_from_stat("balance", GameState.get_stat("balance"))
		_:
			pass


## 后处理氛围跟随天象：暗角强度与色温按美术表切换
func _apply_weather_mood() -> void:
	var pp := get_node_or_null("/root/PostProcess")
	if pp == null or not pp.has_method("set_mood"):
		return
	var mode := "calm"
	if weather != null:
		mode = weather.mode
	var cfg: Dictionary = WEATHER_MOOD.get(mode, WEATHER_MOOD["calm"])
	pp.set_mood(float(cfg["vignette"]), Color(str(cfg["tint"])))


func _on_stat_changed(_key: String, _value: float) -> void:
	_refresh_stats()
	_sync_weather_intensity()


## 成就解锁提示（右上角淡入淡出，不打断剧情）
func _on_achievement_unlocked(_id: String, title: String) -> void:
	var toast := Label.new()
	toast.name = "AchievementToast"
	toast.text = "成就解锁 · %s" % title
	toast.add_theme_font_size_override("font_size", 22)
	toast.add_theme_color_override("font_color", Color("#FFD54F"))
	toast.position = Vector2(760, 120)
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(toast)
	toast.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(toast, "modulate:a", 1.0, 0.2)
	tw.tween_interval(1.6)
	tw.tween_property(toast, "modulate:a", 0.0, 0.4)
	tw.tween_callback(toast.queue_free)


## 科学卡角标：节点带 science_card 时解锁并显示可点角标
func _apply_card_chip(node: Dictionary) -> void:
	if _card_chip == null:
		return
	var card_id := str(node.get("science_card", ""))
	_current_card = card_id
	if card_id == "":
		_card_chip.visible = false
		return
	GameState.unlock_card(card_id)
	var card_title := card_id
	if runner != null and runner.data != null:
		var cards: Dictionary = runner.data.get_section("science_cards")
		if cards.has(card_id):
			var card: Dictionary = cards[card_id]
			card_title = str(card.get("title", card_id))
	_card_chip.text = "来源卡 · " + card_title
	_card_chip.visible = true


## 章节标题 + 当前场景名（章节数据里 scenes 段是中文场景名）
func _chapter_text() -> String:
	var title := GameState.chapter_title
	if runner == null or runner.data == null or _current_scene == "":
		return title
	var scene_name := str(runner.data.get_section("scenes").get(_current_scene, ""))
	return title if scene_name == "" else "%s · %s" % [title, scene_name]


## 说话人颜色：章节数据 characters.<id>.color = green / cyan / warm / neutral
## 对应美术规范三色编码（有益绿 / 中性青蓝 / 暖光 / 中性白）。
func _speaker_color(node: Dictionary) -> Color:
	var characters: Dictionary = runner.data.get_section("characters") if runner != null and runner.data != null else {}
	var sid := str(node.get("speaker_id", ""))
	if not characters.has(sid):
		return Palette.MICRO_TEXT
	var color_key := str((characters[sid] as Dictionary).get("color", "neutral"))
	match color_key:
		"green":
			return Palette.MICRO_BENEFICIAL
		"cyan":
			return Palette.MICRO_NEUTRAL
		"warm":
			return Palette.REALITY_ACCENT
		_:
			return Palette.MICRO_TEXT
