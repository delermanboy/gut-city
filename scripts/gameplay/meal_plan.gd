extends Control
## 配餐玩法（数据驱动）：读取章节 JSON 的 gameplay.<pending_gameplay_id> + gameplay.food_cards。
## 只负责表现与输入，规则计算在 MealPlanModel；结算后用 on_complete / on_fail 的 effects 回流数值。

const CHAPTER1_SCRIPT := "res://data/chapter1.json"

@onready var title_label: Label = $TopBar/TitleLabel
@onready var stats_label: RichTextLabel = $TopBar/StatsLabel
@onready var intro_label: Label = $Panel/VBox/Intro
@onready var progress_label: Label = $Panel/VBox/MeterRow/ProgressLabel
@onready var scfa_label: Label = $Panel/VBox/MeterRow/SCFALabel
@onready var diversity_label: Label = $Panel/VBox/MeterRow/DiversityLabel
@onready var hand_box: Control = $Panel/VBox/Hand
@onready var picked_label: Label = $Panel/VBox/Picked
@onready var confirm_btn: Button = $Panel/VBox/Actions/ConfirmBtn
@onready var round_result: Label = $Panel/VBox/RoundResult
@onready var continue_btn: Button = $Panel/VBox/Actions/ContinueBtn

var model := MealPlanModel.new()

## 食物卡白模图标映射（assets/src/icons/icon_food_*_64.svg），按卡名匹配，缺失时无图标。
const FOOD_ICONS := {
	"杂粮饭": "rice",
	"炒青菜": "veggie",
	"豆腐": "tofu",
	"豆类": "beans",
	"水果": "fruit",
	"饭团": "onigiri",
	"炸鸡": "chicken",
	"可乐": "soda",
	"加工肉": "meat",
}

var _buttons: Dictionary = {}
var _state := "picking"  # picking / round_result / finished
## 重抽手牌：每回合限一次（换手牌、清本回合已选，不推进 round_index）
var _reroll_used := false


func _ready() -> void:
	stats_label.text = GameState.stats_bbcode()
	DocPaper.attach(self, false, true, false)
	confirm_btn.pressed.connect(_on_confirm_pressed)
	continue_btn.pressed.connect(_on_continue_pressed)
	var chapter := DialogueData.load_file(_resolve_script())
	var gameplay: Dictionary = chapter.get_section("gameplay")
	var gameplay_id := GameState.pending_gameplay_id
	if gameplay_id == "" and not gameplay.is_empty():
		# 直接打开玩法场景（截图/调试）时兜底用第一个玩法配置
		gameplay_id = str(gameplay.keys()[0])
		GameState.pending_gameplay_id = gameplay_id
	if not gameplay.has(gameplay_id):
		_fail("找不到玩法配置：%s" % gameplay_id)
		return
	var cfg: Dictionary = gameplay[gameplay_id]
	var debug_seed := _debug_seed()
	model.setup(cfg, gameplay.get("food_cards", {}), debug_seed)
	title_label.text = str(cfg.get("title", "配餐"))
	if debug_seed >= 0:
		title_label.text += "（调试 seed %d）" % debug_seed
	intro_label.text = str(cfg.get("intro", ""))
	_build_hand()
	_build_v14_stage()
	_refresh()


## 固定 seed 调试入口：godot --path . -- --seed=12345，或环境变量 MEAL_SEED=12345
func _debug_seed() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			var raw := arg.trim_prefix("--seed=")
			if raw.is_valid_int():
				return int(raw)
	var env_seed := OS.get_environment("MEAL_SEED")
	if env_seed.is_valid_int():
		return int(env_seed)
	return -1


func _resolve_script() -> String:
	if GameState.script_path != "":
		return GameState.script_path
	return CHAPTER1_SCRIPT


## 底物卡卡面文件（assets/art/cards/<名>.png），文件名与卡 id 不一致的在 CARD_ART 里映射


## 卡面框：文牍风（v2）——0 圆角、无胶囊；常态只留底部 1px 细线，选中才提亮描边
func _apply_card_frame(btn: Button) -> void:
	btn.add_theme_stylebox_override("normal", _card_style(false, false))
	btn.add_theme_stylebox_override("hover", _card_style(true, false))
	btn.add_theme_stylebox_override("pressed", _card_style(false, true))
	btn.add_theme_stylebox_override("focus", _card_style(false, false, true))
	btn.add_theme_stylebox_override("disabled", _card_style(false, false, false, true))


func _card_style(hover: bool, picked: bool, focus: bool = false, disabled: bool = false) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	# 牌面本身由 card_frame.png 绘制，按钮只负责「落在台面上的接触阴影」
	sb.bg_color = Color(0, 0, 0, 0)
	sb.set_corner_radius_all(0)
	sb.border_width_bottom = 0
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.48 if hover else 0.42)
	sb.shadow_size = 9
	sb.shadow_offset = Vector2(2, 14)
	if picked:
		# 选中=被抬离桌面：阴影留在原位、变大变淡（离得越远越散）
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.26)
		sb.shadow_size = 20
		sb.shadow_offset = Vector2(2, 26)
	if focus:
		# focus 必须与 normal 可分辨（P0 五态）：顶部 1px 琥珀刻线 + 略微抬离台面。
		# 沿用「文牍纸页」语汇，不加发光、不加圆角。
		sb.border_width_top = 1
		sb.border_color = Color(0.788, 0.525, 0.180, 0.92)
		sb.shadow_size = 13
		sb.shadow_offset = Vector2(2, 18)
	if disabled:
		# disabled = 牌被收走只留压印：阴影几乎没了，纸页贴在桌面上
		sb.shadow_color = Color(0.0, 0.0, 0.0, 0.16)
		sb.shadow_size = 4
		sb.shadow_offset = Vector2(1, 6)
	sb.content_margin_left = 6.0
	sb.content_margin_right = 6.0
	sb.content_margin_top = 6.0
	sb.content_margin_bottom = 6.0
	return sb


## 手牌 = 账页式错落（收掉审计观察位里的「横排等距菜单」）：
## 沿一条账线摆开，逐张错落高度 + 微倾 + 相邻压叠；顺序导航 ←/→（Tab 也行）。
const CARD_SIZE := Vector2(232, 330)   # 整组缩 15%：让发光菌城露出来
const CARD_FRAME_PATH := "res://assets/art/ui/card_frame.png"
const CARD_STEP := 236.0        # 小于牌宽 → 相邻压叠，不是等距横排
const CARD_TOP := 12.0
const CARD_LIFT_HOT := 14.0
const CARD_LIFT_PICKED := 8.0
const LEDGER_RULE_Y := 382.0
const CARD_TILT := [-1.2, 0.9, -0.8, 1.1, -0.6]
const CARD_DROP := [0.0, -14.0, 8.0, -10.0, 12.0]

## 卡面文件名与卡 id 不一致的两张（美术资产按底物名命名）
const CARD_ART := {
	"inulin": "fructan",
	"cellulose": "bran_fiber",
}

var _cards: Array[Button] = []
var _ledger_rule: ColorRect


## 卡面 + 名称 + 数值叠在按钮上（子节点不吃鼠标，点击仍归按钮）
func _build_hand() -> void:
	for child in hand_box.get_children():
		child.queue_free()
	_buttons.clear()
	_cards.clear()
	_ledger_rule = null
	if _state != "picking":
		return
	for card_id in model.hand:
		var card: Dictionary = model.cards.get(card_id, {})
		var btn := Button.new()
		btn.name = "Card_%s" % card_id
		btn.toggle_mode = true
		btn.custom_minimum_size = CARD_SIZE
		btn.focus_mode = Control.FOCUS_ALL
		btn.text = ""
		_apply_card_frame(btn)
		# ① 卡牌底板（美术 941×1340 透明底：纸纹 + 手裁波形边 + 底部侧壁 + 顶部压印带 + 中央净区）
		var frame_tex := CARD_FRAME_PATH
		if ResourceLoader.exists(frame_tex):
			var frame := TextureRect.new()
			frame.name = "CardFrame"
			frame.texture = load(frame_tex)
			frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			frame.stretch_mode = TextureRect.STRETCH_SCALE
			frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
			frame.position = Vector2.ZERO
			frame.size = CARD_SIZE
			btn.add_child(frame)
		# ② 序号刻在顶部压印带上（不是左上角浮着）
		var idx_label := Label.new()
		idx_label.name = "Index"
		idx_label.text = "NO.%02d" % (_cards.size() + 1)
		idx_label.position = Vector2(0, 16)
		idx_label.size = Vector2(CARD_SIZE.x, 18)
		idx_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		idx_label.add_theme_font_size_override("font_size", 13)
		idx_label.add_theme_color_override("font_color", Color(0.36, 0.42, 0.48, 0.95))
		idx_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(idx_label)
		# ③ 底物图缩进中央净区（净区再往里收 6px），名称/数值压在净区下沿
		var inset := MarginContainer.new()
		inset.name = "CleanArea"
		inset.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inset.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inset.add_theme_constant_override("margin_left", 54)
		inset.add_theme_constant_override("margin_right", 74)
		inset.add_theme_constant_override("margin_top", 42)
		inset.add_theme_constant_override("margin_bottom", 34)   # 信息块落在牌下三分之一，不贴底边
		btn.add_child(inset)
		var box := VBoxContainer.new()
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_theme_constant_override("separation", 4)
		box.alignment = BoxContainer.ALIGNMENT_END   # 牌名+数值贴牌的下半区，不留在上半截空着
		inset.add_child(box)
		var face_path := "res://assets/art/cards/%s.png" % CARD_ART.get(card_id, card_id)
		# 只认新卡面 PNG（assets/art/cards/<名>.png）；没新图就不画卡面，不回退旧 SVG 剪贴画
		if ResourceLoader.exists(face_path):
			var face := TextureRect.new()
			face.texture = load(face_path)
			face.custom_minimum_size = Vector2(0, 150)
			face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			face.mouse_filter = Control.MOUSE_FILTER_IGNORE
			box.add_child(face)
		var name_label := Label.new()
		name_label.text = str(card.get("name", card_id))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT   # 左置：不被相邻牌压住
		name_label.clip_text = true
		name_label.add_theme_font_size_override("font_size", 21)
		name_label.add_theme_color_override("font_color", Color("#241C14"))
		name_label.add_theme_color_override("font_shadow_color", Color(1, 1, 1, 0.30))
		name_label.add_theme_constant_override("shadow_offset_y", 1)
		name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(name_label)
		var stat_label := Label.new()
		stat_label.text = "纤%d 油%d 糖%d" % [
			int(card.get("fiber", 0)),
			int(card.get("fat", 0)),
			int(card.get("sugar", 0)),
		]
		stat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT   # 同上：数值必须读全
		stat_label.clip_text = true
		stat_label.add_theme_font_size_override("font_size", 13)
		stat_label.add_theme_color_override("font_color", Color("#5B4A36"))
		stat_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(stat_label)
		btn.toggled.connect(_on_card_toggled.bind(card_id))
		btn.mouse_entered.connect(_on_card_hover.bind(btn, true))
		btn.mouse_exited.connect(_on_card_hover.bind(btn, false))
		btn.focus_entered.connect(_refresh_card_lift.bind(btn))
		btn.focus_exited.connect(_refresh_card_lift.bind(btn))
		hand_box.add_child(btn)
		_cards.append(btn)
		_buttons[card_id] = btn
	_build_ledger_rule()
	_layout_hand()
	if not hand_box.resized.is_connected(_layout_hand):
		hand_box.resized.connect(_layout_hand)
	if not _cards.is_empty():
		_cards[0].grab_focus.call_deferred()


## 账线：一条压在所有牌下面的细横线，牌是「摆」在账页上的，不是贴在卡片格里
func _build_ledger_rule() -> void:
	_ledger_rule = ColorRect.new()
	_ledger_rule.name = "LedgerRule"
	_ledger_rule.color = Color(0.141, 0.212, 0.361, 0.55)
	_ledger_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ledger_rule.position = Vector2(0, LEDGER_RULE_Y)
	_ledger_rule.size = Vector2(0, 1)
	hand_box.add_child(_ledger_rule)


## 扇形错落：三张牌像摆在台面上的一手牌——中间高、两侧低，逐张外倾 ±1.5°，相邻压叠；
## 选中的那张提到最上层并抬起 6px（不是整组一起抬）。
func _layout_hand() -> void:
	if _cards.is_empty():
		return
	var count := _cards.size()
	# 选中时整手牌散开一点：选中的牌会盖住右邻牌的左缘，散开 32px 保证被盖那张的数值仍读全
	var any_picked := false
	for b in _cards:
		if b.button_pressed:
			any_picked = true
			break
	var step := 206.0 if any_picked else 186.0   # 步进 < 牌宽 232 → 始终压叠（选中时略散开保数值可读）
	var span := CARD_SIZE.x + step * float(count - 1)
	var origin_x := maxf(0.0, (hand_box.size.x - span) * 0.5)
	for i in count:
		var btn := _cards[i]
		var t := 0.0 if count <= 1 else float(i) / float(count - 1)
		btn.size = CARD_SIZE
		btn.pivot_offset = CARD_SIZE * 0.5
		btn.rotation_degrees = lerpf(-2.2, 2.2, t)
		var arc := absf(t - 0.5) * 34.0        # 中间高、两侧低 = 扇形
		var base := Vector2(origin_x + step * float(i), CARD_TOP + arc)
		btn.set_meta("base_pos", base)
		# 层序：选中 > hover > 其余；同层按 index。
		# 用 move_child 到最末，不用 z_index —— z_as_relative + 父容器子节点顺序会把 z_index 吃掉
		# （实测：设了 300 仍被 03 压住）。下一个维护者别再回去试 z_index。
		var hovered := bool(btn.get_meta("hovered", false))
		btn.z_index = 300 if btn.button_pressed else (200 if hovered else i)
		if btn.button_pressed:
			hand_box.move_child(btn, hand_box.get_child_count() - 1)
		btn.position = base - Vector2(0, _card_lift(btn))
	if _ledger_rule != null:
		_ledger_rule.visible = false            # 台面上不画账线，牌直接躺在桌上


## 抬起量：悬停/聚焦 14px，选中 8px（不做缩放，不弹跳）
func _card_lift(btn: Button) -> float:
	if not is_instance_valid(btn):
		return 0.0
	if btn.has_focus() or bool(btn.get_meta("hovered", false)):
		return CARD_LIFT_HOT
	return CARD_LIFT_PICKED if btn.button_pressed else 0.0


func _refresh_card_lift(btn: Button) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	var base: Vector2 = btn.get_meta("base_pos", btn.position)
	var target_y := base.y - _card_lift(btn)
	var tw := create_tween()
	tw.tween_property(btn, "position:y", target_y, 0.12) \
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _on_card_hover(btn: Button, on: bool) -> void:
	if not is_instance_valid(btn):
		return
	btn.set_meta("hovered", on)
	_refresh_card_lift(btn)


## 顺序导航：←/→ 在牌之间移动焦点（越界回绕），回车/空格按按钮自身逻辑切换
func _input(event: InputEvent) -> void:
	if _state != "picking" or _cards.is_empty():
		return
	if event.is_action_pressed("ui_right"):
		_move_focus(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_left"):
		_move_focus(-1)
		get_viewport().set_input_as_handled()


func _move_focus(step: int) -> void:
	var current := 0
	for i in _cards.size():
		if _cards[i].has_focus():
			current = i
			break
	var next := wrapi(current + step, 0, _cards.size())
	_cards[next].grab_focus()


func _on_card_toggled(pressed: bool, card_id: String) -> void:
	if _state != "picking":
		return
	if pressed:
		if not model.toggle_pick(card_id):
			var btn: Button = _buttons.get(card_id)
			if btn != null:
				btn.set_pressed_no_signal(false)
			picked_label.text = "本回合最多选 %d 样（已选 %d）" % [model.picks_per_round, model.picks.size()]
			return
	else:
		model.unpick(card_id)
	_refresh()
	_layout_hand()   # 层序规则：选中 > hover > 其余（改选后立刻重排列序，不能等下一帧）
	var card_btn: Button = _buttons.get(card_id)
	_refresh_card_lift(card_btn)


func _refresh() -> void:
	progress_label.text = "第 %d / %d 回合" % [mini(model.round_index + 1, model.rounds_total), model.rounds_total]
	scfa_label.text = "产酸 %d  /  目标 %d" % [model.scfa, model.target_scfa]
	diversity_label.text = "多样性 %d" % model.diversity
	picked_label.text = "已选 %d / %d —— %s" % [
		model.picks.size(),
		model.picks_per_round,
		"，".join(PackedStringArray(_food_names(model.picks))) if not model.picks.is_empty() else "← → 选牌 · 点牌或回车入单",
	]
	confirm_btn.disabled = not model.can_confirm()
	_sync_card_index()
	_sync_v14()


## ================= v14 实机版式 =================
## 版式**只有一份**：scripts/gameplay/mealplan_view.gd（MealPlanView），mock 也用它。
## 这里只做两件事：把状态喂进去、把点击区盖上去。不写任何坐标常量（除点击区从 CARDS 读）。
var _view: MealPlanView


func _build_v14_stage() -> void:
	# 老结构退场：只隐藏，不删（SelfTest 还按节点路径读它们）
	for path in ["TopBar", "Panel"]:
		var node := get_node_or_null(path) as CanvasItem
		if node != null:
			node.visible = false
	_view = MealPlanView.new()
	_view.name = "MealPlanView"
	_view.auto_build = false
	# 设计坐标是 1920×1080，逻辑视口 1280×720 → 整体 ×2/3，和剧情页/动效同一套换算
	var stage := Control.new()
	stage.name = "V14Root"
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.size = Vector2(MealPlanView.W, MealPlanView.H)
	stage.scale = Vector2(2.0 / 3.0, 2.0 / 3.0)
	add_child(stage)
	stage.add_child(_view)
	var hit := Control.new()
	hit.name = "V14Hit"
	hit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hit.size = Vector2(MealPlanView.W, MealPlanView.H)
	stage.add_child(hit)
	# 手牌点击区：**不旋转，并内缩一圈**。
	# 门禁 1905 实测：`Button` 旋转之后 `get_global_rect()` 是外接矩形，相邻两张牌压了 22.4px，
	# 五边取样时点左边那张会打到右边那张（玩家视角就是「点错牌」）。视觉牌仍旧是歪的
	# （由版式层画），点击区只取它内部一块不旋转的内框——手感不变，命中不再互相吃。
	var hit_inset := 36.0
	for i in 3:
		var c: Dictionary = MealPlanView.CARDS[i]
		var b := Button.new()
		b.flat = true
		b.focus_mode = Control.FOCUS_NONE
		b.position = (c["pos"] as Vector2) + Vector2(hit_inset, hit_inset)
		b.size = (c["size"] as Vector2) - Vector2(hit_inset, hit_inset) * 2.0
		b.pressed.connect(_on_v14_card.bind(i))
		hit.add_child(b)
	_v14_slot_button(hit, MealPlanView.PRIMARY_SLOT, "primary").pressed.connect(_on_confirm_pressed)
	# 次槽不是「继续剧情」：11-01 16:4x 前这里错接 _on_continue_pressed，
	_v14_slot_button(hit, MealPlanView.SECONDARY_SLOT, "secondary").pressed.connect(_on_secondary_pressed)
	# 「整屏没有 intro 文案」）。挪到舞台层、招牌下面一行，跟着设计坐标走，任何阶段都在。
	intro_label.reparent(stage)
	intro_label.visible = true
	# 换了父亲，旧的锚点还在（原来贴在 VBox 里，底部锚到 1.0 会被拉成整条）→ 先归零再钉尺寸
	intro_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	intro_label.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	intro_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	intro_label.position = Vector2(168, 170)
	intro_label.size = Vector2(840, 26)
	intro_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	intro_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	intro_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	intro_label.clip_text = false
	intro_label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	intro_label.add_theme_font_size_override("font_size", 17)
	intro_label.add_theme_color_override("font_color", Color("#E8F1F4"))
	intro_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.88))
	intro_label.add_theme_constant_override("shadow_offset_x", 0)
	intro_label.add_theme_constant_override("shadow_offset_y", 1)
	# 容器那套 layout 还会在后续帧把高度拉满。这里把尺寸钉进 custom_minimum_size 并开裁剪，
	# 每次刷视图再钉一遍（_pin_intro_rect），保证「框就是这一行字」。
	_pin_intro_rect()


## 把 intro 那一行钉在设计位 (168,170) 840×26：容器残留的 layout 会把它拉成整列高。
func _pin_intro_rect() -> void:
	if intro_label == null:
		return
	intro_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	intro_label.custom_minimum_size = Vector2(840, 26)
	intro_label.position = Vector2(168, 170)
	intro_label.size = Vector2(840, 26)
	intro_label.clip_text = true


## 点击区按 MealPlanView 的槽常量建（两边共用一个来源），并把 hover / 按下两态送回版式层；
## 版式层只改位移与色调、不重建版面，否则悬停会闪。
func _v14_slot_button(parent: Control, r: Rect2, slot_key: String) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	b.position = r.position
	b.size = r.size
	parent.add_child(b)
	b.mouse_entered.connect(func() -> void:
		if _view != null:
			_view.set_slot_state(slot_key, 1))
	b.mouse_exited.connect(func() -> void:
		if _view != null:
			_view.set_slot_state(slot_key, 0))
	b.button_down.connect(func() -> void:
		if _view != null:
			_view.set_slot_state(slot_key, 2))
	b.button_up.connect(func() -> void:
		if _view != null:
			_view.set_slot_state(slot_key, 1 if r.has_point(b.get_local_mouse_position()) else 0))
	return b


func _on_v14_card(i: int) -> void:
	if _state != "picking" or i < 0 or i >= model.hand.size():
		return
	model.toggle_pick(model.hand[i])
	_refresh()


## 状态 → 版式：唯一 builder 只认这一组数
func _sync_v14() -> void:
	if _view == null:
		return
	var cards: Array = []
	for cid in model.hand:
		var def: Dictionary = model.cards.get(cid, {})
		var fiber := int(def.get("fiber", 0))
		var fat := int(def.get("fat", 0))
		var sugar := int(def.get("sugar", 0))
		var food := "food_cellulose.png"
		if fat >= fiber and fat >= sugar:
			food = "food_oil_drop.png"
		elif sugar >= fiber and sugar >= fat:
			food = "food_syrup.png"
		cards.append({
			"name": str(def.get("name", cid)),
			"stat": "纤 %d · 油 %d · 糖 %d" % [fiber, fat, sugar],
			"food": food,
		})
	_view.state["cards"] = cards
	_view.state["round"] = mini(model.round_index + 1, model.rounds_total)
	_view.state["rounds_total"] = model.rounds_total
	_view.state["diversity"] = model.diversity
	_view.state["scfa"] = model.scfa
	_view.state["scfa_goal"] = model.target_scfa
	_view.state["lamp_on"] = clampi(model.diversity, 0, 4)
	_view.state["primary_text"] = "落料 · 结算本回合" if _state == "picking" \
		else ("继续剧情 →" if _state == "finished" else "下一回合 →")
	# 次槽：结算中不显示（这时只剩「下一回合」，两个槽都在会诱人点错）；
	# picking 显示「重抽手牌」，用掉这一次后变成状态字，不再可点。
	_view.state["secondary_visible"] = _state != "round_result"
	if _state == "finished":
		_view.state["secondary_text"] = "继续剧情 →"
	elif _state == "round_result":
		_view.state["secondary_text"] = ""
	elif _reroll_used:
		_view.state["secondary_text"] = "已重抽 · 本回合"
	else:
		_view.state["secondary_text"] = "重抽手牌"
	# 位置等美术师在整屏里给（形态届时按墙面刻字重做）。位置没到之前先只做这一条门控，
	# 不让它横穿第 2/3 回合的墙面。
	intro_label.visible = (model.round_index == 0) and _state == "picking"
	_view.rebuild()
	_pin_intro_rect()


## 序号跟随选中态：入单的那张转青绿，其余留灰
func _sync_card_index() -> void:
	for card_id in _buttons.keys():
		var btn: Button = _buttons[card_id]
		if not is_instance_valid(btn):
			continue
		var idx_label := btn.get_node_or_null("Index") as Label
		if idx_label != null:
			idx_label.add_theme_color_override("font_color",
				Color("#B8E62E") if btn.button_pressed else Color("#5A6B7E"))


func _food_names(card_ids: Array) -> Array[String]:
	var names: Array[String] = []
	for card_id in card_ids:
		names.append(str(model.cards.get(card_id, {}).get("name", card_id)))
	return names


func _on_confirm_pressed() -> void:
	match _state:
		"picking":
			var summary := model.confirm_round()
			for btn in _buttons.values():
				(btn as Button).disabled = true
			_state_round_result(summary)
		"round_result":
			if model.is_finished():
				_finish()
			else:
				_state = "picking"
				round_result.text = ""
				model.start_round()
				_build_hand()
				confirm_btn.text = "结算本回合"
				_reroll_used = false
			_refresh()
		# （_sync_v14 只区分 picking / 非 picking），点它 match 无分支 → 什么都不发生，玩家永远出不去。
		"finished":
			_on_continue_pressed()


## 次槽分派：picking = 重抽手牌（每回合 1 次）；finished = 继续剧情；结算中无次槽。
## start_round() 只换手牌 + 清空本回合已选，不动 round_index —— 正好就是「重抽」，
## 不需要在 model 里新加方法（也不该加：抽牌规则只应有一份）。
func _on_secondary_pressed() -> void:
	match _state:
		"finished":
			_on_continue_pressed()
		"picking":
			if _reroll_used:
				return
			_reroll_used = true
			model.start_round()
			_build_hand()
			_layout_hand()
			_refresh()
		_:
			pass


func _state_round_result(summary: Dictionary) -> void:
	_state = "round_result"
	round_result.text = "第 %d 回合：纤维 %d · 脂肪 %d → 产酸 +%d（累计 %d）；多样性 +%d -%d = %d" % [
		int(summary["round"]), int(summary["fiber"]), int(summary["fat"]),
		int(summary["scfa_gain"]), int(summary["scfa_total"]),
		int(summary["diversity_gain"]), int(summary["diversity_loss"]), int(summary["diversity"]),
	]
	confirm_btn.text = "看结算  →" if bool(summary["finished"]) else "下一回合  →"
	confirm_btn.disabled = false
	# 结算态必须刷一次视图：`secondary_visible` 是在 `_sync_v14()` 里按 `_state` 算的，
	# 而 `_sync_v14()` 只由 `_refresh()` 调。这里不补这一句，进结算后视图还拿着 picking 时
	# 的 `true`，次槽照画——「结算中点重抽没反应」看着像逻辑对、其实是它还在屏上。
	_refresh()


func _finish() -> void:
	_state = "finished"
	var res := model.result()
	GameState.apply_effects(res["effects"])
	# 写菌群名单（GDD v4 · A 项）：本章喂了什么 → 谁上工，三桥/洪水后续按名单算
	GameState.colony_apply_meal(model.colony_summary())
	GameState.unlock_achievement("first_step")
	if bool(res["success"]):
		GameState.unlock_achievement("balanced_wall")
	GameState.log_choice("gameplay:%s" % GameState.pending_gameplay_id,
		"配餐结算：产酸 %d / 目标 %d，多样性 %d" % [int(res["scfa"]), int(res["target"]), int(res["diversity"])])
	GameState.save_game()
	var verdict := "达成目标" if bool(res["success"]) else "未达成目标"
	var note := str(res.get("note", ""))
	round_result.text = "%s：产酸 %d / 目标 %d，多样性 %d。%s" % [
		verdict, int(res["scfa"]), int(res["target"]), int(res["diversity"]), note
	]
	round_result.text += "\n数值回流已结算，继续剧情。"
	confirm_btn.visible = false
	continue_btn.disabled = false
	continue_btn.grab_focus()
	stats_label.text = GameState.stats_bbcode()
	# secondary_visible=false、主槽文字还是「下一回合 →」→ 屏幕上没有任何可点的东西。
	# 与 _state_round_result() 末尾补 _refresh() 是同一个病，同一个修法。
	_refresh()


func _on_continue_pressed() -> void:
	var back := GameState.pending_return_node
	GameState.pending_return_node = ""
	if back == "":
		SceneRouter.goto_title()
		return
	GameState.node_id = back
	GameState.save_game()
	SceneRouter.goto_story()


## 删掉整块大面板、零常驻顶栏；文字只留台面边缘一行提示，数值改成台面刻痕；
## 底部两个按钮取消 → 右下「一行带箭头文字 + 印章式结算戳」。


func _fail(message: String) -> void:
	push_error("[配餐] " + message)
	title_label.text = "玩法配置缺失"
	intro_label.text = message
	confirm_btn.visible = false
	continue_btn.disabled = false
	_state = "finished"


