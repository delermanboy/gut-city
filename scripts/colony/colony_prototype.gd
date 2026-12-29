extends Control
## 菌群构筑（规格见 docs/菌群构筑-机制规格-v1.md）：
## 卡组不是买来的，是养出来的——手牌按四菌配比加权，配比随投喂变化。
##
## 11-01 17:0x 换皮（按 docs/art/菌群构筑-换皮-实装坐标表-v1.md，1920×1080 设计像素 1:1）：
## 底板 / 石案 / 记录板三层贴图打底，顶栏与内容层改自由布局（不再用 VBox 推），
## 路线牌 520×270、手牌 260×185，卡面文字全部程序排、宽度按刻槽内缩、超了先降字号。
## **逻辑一行没动**：model 的调用顺序、事件绑定、数据文件都不变。

const DATA_PATH := "res://data/deck_builder.json"
const COPY_PATH := "res://data/colony_log_copy.json"
const TEXTURE_DIR := "res://assets/ui/colony/"
## 设计像素 → 视口像素（工程 1280×720 基准，design/1.5）；根节点下的控件要自己折算
const ART_SCALE := 1.5

## §1 版心
const SAFE_X0 := 120.0
const SAFE_X1 := 1800.0
const CARD_SEP := 36.0
const ROUTE_CARD := Vector2(520, 270)      # 牌面 500×250，四周 10px 接触影
const ROUTE_TEXT_W := 432.0                # 520 − 左右刻槽 44×2
const HAND_CARD := Vector2(260, 185)       # 牌面 240×165
const HAND_TEXT_W := 196.0                 # 260 − 左右 32×2
const HAND_Y_PRESETS := 330.0
const HAND_Y_ROUND := 415.0

## §3.3 卡面文字规格：字体 / 字号 / 位置 / 颜色
const ROUTE_NAME := {"x": 44.0, "y": 40.0, "px": 36, "h": 52.0, "min_px": 33, "spacing": 0.0}
## 行距 1.5（美术 11-01：1.35 偏紧）；正文末行底与配比行留 ≥16，离牌底 ≥24
const ROUTE_DESC := {"x": 44.0, "y": 104.0, "px": 20, "h": 80.0, "min_px": 18, "max_lines": 2, "spacing": 0.5}
const ROUTE_SHARE := {"x": 44.0, "y": 200.0, "px": 18, "h": 26.0, "spacing": 0.0}
const HAND_NAME := {"x": 32.0, "y": 30.0, "px": 22, "h": 32.0}
const HAND_DESC := {"x": 32.0, "y": 74.0, "px": 16, "h": 50.0, "min_px": 14, "max_lines": 2, "spacing": 0.1}
const HAND_SPECIES := {"x": 32.0, "y": 133.0, "px": 15, "h": 22.0}
## 手牌卡三段之间的间距（美术 11-01：标题/正文 12、正文/来源 8）
const HAND_GAP_NAME := 12.0
const HAND_GAP_DESC := 11.0

const INK_ROUTE := Color("#160E04")
const INK_ROUTE_DESC := Color("#1A1105")
const INK_ROUTE_SHARE := Color("#180F04")
const EDGE_ROUTE := Color("#F0D8A8")       # 阴刻：暗字 + 1px 字脚受光
const INK_HAND := Color("#231A12")
const INK_HAND_DESC := Color("#2E2318")
const INK_HAND_SPECIES := Color("#80582C")
const INK_REVEAL := Color("#96601E")
const INK_REVEAL_DESC := Color("#785428")
const LOG_INK := Color("#E9DEC6")
const LOG_CHAIN_INK := Color("#F0BE6E")
## 结算按钮：木底压暗 + 亮米字（字与底的对比度实测见 docs/tech/_check/colony-五条读数.txt）
const SETTLE_WOOD_TINT := Color(0.42, 0.37, 0.32)
const SETTLE_DIM := Color(0.94, 0.94, 0.94)

## 避头尾（§4.1）：收尾标点不许落行首，开引号/开括号不许留行尾
const NO_LINE_START := "，。、；：？！）」』】》〉…—～·%”’·"
const NO_LINE_END := "（「『【《〈“‘"

const FONT_SERIF: FontFile = preload("res://assets/fonts/NotoSerifSC-Bold.otf")
const FONT_SANS: FontFile = preload("res://assets/fonts/NotoSansSC-Regular.otf")
const FONT_SANS_BOLD: FontFile = preload("res://assets/fonts/NotoSansSC-Bold.otf")

@onready var title_label: Label = $TopBar/TitleLabel
@onready var round_label: Label = $TopBar/RoundLabel
@onready var score_label: Label = $TopBar/ScoreLabel
@onready var barrier_label: Label = $TopBar/BarrierLabel
@onready var scale_btn: Button = $TopBar/ScaleBtn
@onready var back_btn: Button = $TopBar/BackBtn
@onready var pool_label: Label = $Panel/VBox/PoolLabel
@onready var shares_label: Label = $Panel/VBox/SharesLabel
@onready var hand_box: HBoxContainer = $Panel/VBox/Hand
@onready var evict_row: HBoxContainer = $Panel/VBox/EvictRow
@onready var log_label: RichTextLabel = $Panel/VBox/LogLabel
@onready var hint_label: Label = $Panel/VBox/HintLabel
@onready var settle_btn: Button = $Panel/VBox/SettleBtn

var model := ColonyModel.new()
var cfg: Dictionary = {}
var copy: Dictionary = {}
var _scale := 1
var _preset := "balanced"
var _started := false
var _log_panel: Panel


func _ready() -> void:
	settle_btn.pressed.connect(_on_settle_pressed)
	scale_btn.pressed.connect(_on_scale_pressed)
	# 回标题（标题页入口进来的，得能回去；不进主线，不写剧情存档）。
	back_btn.pressed.connect(func(): SceneRouter.goto_title())
	# 顶栏两个窄按钮：slim 木牌底（贴图 302×48）。BtnSkin 的 slim 档九宫格左右边是 70px，
	# 比按钮本身还宽 → 文字区被挤没、牌面糊成一块。这里沿用它的五态接线，只把四边 margin 归零
	# （整张牌按 200×56 / 180×56 直接缩，破烂木口才不会被九宫格拉直）。
	BtnSkin.apply(scale_btn, "slim")
	BtnSkin.apply(back_btn, "slim")
	_slim_skin(scale_btn)
	_slim_skin(back_btn)
	back_btn.flat = false
	# 两个飘带按钮同宽 200、组右缘对齐 1800（美术 11-01）
	scale_btn.position = Vector2(1364, 88)
	scale_btn.size = Vector2(200, 56)
	back_btn.position = Vector2(1600, 88)
	back_btn.size = Vector2(200, 56)
	BtnSkin.apply(settle_btn, "primary")
	_settle_skin(settle_btn)
	_setup_top_scrim()
	_setup_hint_font()
	_build_log_panel()
	if not FileAccess.file_exists(DATA_PATH):
		hint_label.text = "缺少 data/deck_builder.json"
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(DATA_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		hint_label.text = "卡表解析失败"
		return
	cfg = parsed
	copy = _load_copy()
	title_label.text = "菌群构筑"   # §3.1：原型字样不进成品（原来取 cfg.title，带着「· 交叉喂养原型」）
	# 记录板文字内缩：左 56 躲开左上角铜钉、上 16（表 §3.4）
	var log_box := StyleBoxEmpty.new()
	log_box.content_margin_left = 56.0
	log_box.content_margin_top = 16.0
	log_box.content_margin_right = 16.0
	log_box.content_margin_bottom = 8.0
	log_label.add_theme_stylebox_override("normal", log_box)
	_show_presets()


func _load_copy() -> Dictionary:
	if not FileAccess.file_exists(COPY_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(COPY_PATH))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


## 文案取值：copy 里没有就用兜底串，绝不把 key 打到屏幕上
func _copy_text(path: Array, fallback: String) -> String:
	var node: Variant = copy
	for key in path:
		if typeof(node) != TYPE_DICTIONARY or not (node as Dictionary).has(key):
			return fallback
		node = (node as Dictionary)[key]
	return str(node)


## 结算按钮（两屏同一处）：木底压暗 + 亮米字 #F5EBD8 + 2px 深描边。
## 原状态是「深字压深木」实测 4.11:1、禁用态 2.41:1；压暗木底后见 docs/tech/_check/colony-读数-十项.txt。
## 另外要掐掉 BtnSkin 的 0.1s 跟随：它把禁用态整块压到 0.55，字直接消失。
func _settle_skin(btn: Button) -> void:
	for state in ["normal", "hover", "pressed", "focus", "disabled"]:
		var sb := btn.get_theme_stylebox(state)
		if sb is StyleBoxTexture:
			var dup := (sb as StyleBoxTexture).duplicate() as StyleBoxTexture
			dup.modulate_color = SETTLE_WOOD_TINT
			btn.add_theme_stylebox_override(state, dup)
	btn.add_theme_color_override("font_color", Color("#F5EBD8"))
	btn.add_theme_color_override("font_hover_color", Color("#FFF6E2"))
	btn.add_theme_color_override("font_pressed_color", Color("#E4D2AE"))
	btn.add_theme_color_override("font_focus_color", Color("#FFF6E2"))
	btn.add_theme_color_override("font_disabled_color", Color("#EFE6D2"))
	btn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.92))
	btn.add_theme_constant_override("outline_size", 2)
	var poll := btn.get_node_or_null("__SkinPoll")
	if poll != null:
		poll.stop()
		btn.remove_child(poll)
		poll.queue_free()


## 顶栏文字底衬：背景是亮的建筑群，灰字压上去读不清 → 加一条由上到下的暗纱（不挡木牌）
func _setup_top_scrim() -> void:
	if get_node_or_null("TopScrim") != null:
		return
	var ramp := Image.create(1, 96, false, Image.FORMAT_RGBA8)
	for y in 96:
		var t := float(y) / 95.0
		ramp.set_pixel(0, y, Color(0.02, 0.03, 0.05, 0.72 * pow(1.0 - t, 1.1)))
	var scrim := TextureRect.new()
	scrim.name = "TopScrim"
	scrim.texture = ImageTexture.create_from_image(ramp)
	scrim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	scrim.stretch_mode = TextureRect.STRETCH_SCALE
	scrim.position = Vector2(0, 120)
	scrim.size = Vector2(1920, 200)
	scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(scrim)
	var bench := get_node_or_null("BenchLedge")
	move_child(scrim, bench.get_index() if bench != null else 1)


## 引导文字：左对齐 + 限宽 420，断行自己算（不留单字成行）
func _setup_hint_font() -> void:
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hint_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	hint_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	hint_label.custom_minimum_size = Vector2(420, 0)
	hint_label.size = Vector2(420, 170)


## 记录板：板子按内容收缩，用九宫格贴同一张 log_sheet（四角铆钉保持正圆）
func _build_log_panel() -> void:
	if _log_panel != null:
		return
	var sb := StyleBoxTexture.new()
	var path := TEXTURE_DIR + "log_sheet.png"
	if ResourceLoader.exists(path):
		sb.texture = load(path)
	sb.texture_margin_left = 64.0
	sb.texture_margin_right = 64.0
	sb.texture_margin_top = 56.0
	sb.texture_margin_bottom = 56.0
	_log_panel = Panel.new()
	_log_panel.name = "LogPanel"
	_log_panel.add_theme_stylebox_override("panel", sb)
	_log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_log_panel)
	var sheet := get_node_or_null("LogSheet") as Control
	if sheet != null:
		_log_panel.position = sheet.position
		_log_panel.size = sheet.size
		move_child(_log_panel, sheet.get_index())
		sheet.visible = false
	else:
		_log_panel.position = Vector2(112, 656)
		_log_panel.size = Vector2(1156, 180)


## 行距（额外像素）：主题默认 3px，按 font.get_height 算高度会少算，卡面高度一律显式带上
func _line_spacing(spec: Dictionary) -> float:
	return float(spec.get("spacing", 0.0)) * float(spec.get("px", 0))


## 按内容收缩：宽 = 最长一行 + 左右内缩，高 = 行高 + 上下内缩，横向居中在原记录板带里
func _fit_log_panel(lines: PackedStringArray) -> void:
	if _log_panel == null:
		return
	var font := log_label.get_theme_font("normal_font")
	var px := log_label.get_theme_font_size("normal_font_size")
	var text_w := 320.0
	for line in lines:
		text_w = maxf(text_w, font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x)
	var line_h := float(font.get_height(px)) + 8.0
	var want_w := clampf(text_w + 2.0 * 72.0, 320.0, 1156.0)
	var want_h := clampf(float(lines.size()) * line_h + 2.0 * 56.0, 180.0, 260.0)
	var x := 112.0 + (1156.0 - want_w) * 0.5
	var y := 656.0 + (220.0 - want_h) * 0.5
	# 记录板是根节点下的孩子（没有 2/3 缩放层），位置/尺寸要换成视口像素
	_log_panel.position = Vector2(x, y) / ART_SCALE
	_log_panel.size = Vector2(want_w, want_h) / ART_SCALE
	log_label.position = Vector2(x + 56.0, y + 16.0)
	log_label.size = Vector2(want_w - 72.0, want_h - 32.0)


## 记录板统一入口：文案 + 板子尺寸一起变（少了这步，板子会一直按场景里的 1156×180 撑着）
func _set_log(lines: PackedStringArray) -> void:
	log_label.text = _log_bbcode(lines)
	_fit_log_panel(lines)


## 引导文字统一入口：左对齐 + 自算断行，任何一行不留单字
func _set_hint(text: String, ink: Color) -> void:
	hint_label.text = "\n".join(_wrap_no_orphan(text, FONT_SANS, 19, 420.0))
	hint_label.add_theme_color_override("font_color", ink)
	hint_label.size = Vector2(420, maxf(60.0, float(hint_label.get_line_count()) * 28.0))


## 开局三选一：均衡 / 纤维路线 / 油糖路线（构筑=养护，不做买卡）
func _show_presets() -> void:
	_clear_cards()
	_clear_evict_choice()
	_place_hand_row(HAND_Y_PRESETS, ROUTE_CARD.y)
	for preset in cfg.get("presets", []):
		var data: Dictionary = preset
		var btn := _route_card(data)
		btn.pressed.connect(_on_preset_chosen.bind(str(data.get("id", "balanced"))))
		hand_box.add_child(btn)
	_set_hint("选一个初始菌群配比开局；之后喂什么，就长成什么群落。", Color("#E8DCC0"))
	pool_label.text = "菌群配比决定手牌"
	shares_label.text = ""
	_set_log(PackedStringArray([_copy_text(["empty_logs", "before_start"], "墙还是空的，等你落下第一刀")]))
	settle_btn.text = _copy_text(["settle_button"], "落刀 · 结算这一回合")
	settle_btn.disabled = true
	settle_btn.modulate = SETTLE_DIM
	round_label.text = "第 1 / %d 回合" % int(cfg.get("turn", {}).get("rounds", 8))


func _on_preset_chosen(preset_id: String) -> void:
	_preset = preset_id
	model.setup(cfg, preset_id, 2026)
	_started = true
	_apply_last_use()
	_refresh()


## 跨章因果（GDD-v3:53）：第一章「最后用了什么」影响构筑开局——wall→屏障 +5，feed→压力 −5，封顶 ±5。
## 只生效一次，避免反复进出构筑页叠加。
func _apply_last_use() -> void:
	if bool(GameState.get_flag("last_use_applied", false)):
		return
	var last_use := str(GameState.get_flag("last_use", ""))
	if last_use == "wall":
		GameState.change_stat("barrier", 5.0)
	elif last_use == "feed":
		pass   # TODO(last_use/feed)：stress −5 等策划师定「stress 是否有真读取方」后再接
	if last_use != "":
		GameState.set_flag("last_use_applied", true)


func _refresh() -> void:
	if not _started:
		return
	round_label.text = "第 %d / %d 回合" % [mini(model.round, model.rounds_total), model.rounds_total]
	score_label.text = "分数 %d" % model.score
	barrier_label.text = "屏障 %d" % model.barrier
	scale_btn.text = ["尺度：分子", "尺度：菌", "尺度：菌城", "尺度：宿主"][_scale]
	# 顶栏信息块压成两行，整块收在 120–1800：上一行底物 + 配比，下一行生态位
	var parts: PackedStringArray = []
	for key in model.shares.keys():
		parts.append("%s %.0f%%" % [_species_name(str(key)), float(model.shares[key]) * 100.0])
	pool_label.text = "乙酸 %d · 丁酸 %d · 通用底物 %d · 黏液 %d　　｜　　菌群配比：%s" % [
		int(model.pool.get("acetate", 0)), int(model.pool.get("butyrate", 0)),
		int(model.pool.get("generic", 0)), int(model.pool.get("mucus", 0)), "  ".join(parts),
	]
	# 生态位：在槽的卡（基础位显示为「基础」）
	var slot_names: PackedStringArray = []
	for slot_id in model.slots:
		slot_names.append("基础" if str(slot_id).begins_with("_base_") else model._card_name(str(slot_id)))
	shares_label.text = "生态位 %d/%d：%s" % [model.slots.size(), model.slot_count, "、".join(slot_names)]

	_clear_cards()
	_clear_evict_choice()
	_place_hand_row(HAND_Y_ROUND, HAND_CARD.y)
	# 信息成本：只亮前 preview_visible 张，其余是暗牌
	var visible_count := model.preview_visible()
	var exhausted := model.plays.size() >= model.plays_budget
	for i in model.hand.size():
		var card_id := str(model.hand[i])
		var card: Dictionary = model.cards.get(card_id, {})
		var hidden := i >= visible_count
		var btn := _hand_card(card_id, card, hidden, exhausted)
		btn.pressed.connect(_on_card_pressed.bind(card_id))
		hand_box.add_child(btn)
	if model.can_reveal():
		var reveal := _hand_card("__reveal", {}, false, false)
		reveal.name = "RevealBtn"
		reveal.pressed.connect(func():
			model.reveal_hand()
			_refresh())
		hand_box.add_child(reveal)

	_set_log(_log_lines())
	# 引导轮：显示策划写的示范提示（前三回合靠这个教连锁），之后回到常规提示
	if model.tutorial_hint != "":
		_set_hint(_copy_text(["tutorial_prefix"], "引导 · ") + model.tutorial_hint, Color("#FFD54F"))
	else:
		_set_hint(_copy_text(["hint_default"], "本回合已打 {played} / {budget} 张") \
			.replace("{played}", str(model.plays.size())).replace("{budget}", str(model.plays_per_round)),
			Color("#E8DCC0"))
	settle_btn.text = _copy_text(["settle_button"], "落刀 · 结算这一回合")
	settle_btn.disabled = false
	settle_btn.modulate = Color.WHITE


func _on_card_pressed(card_id: String) -> void:
	if not _started:
		return
	var outcome := model.play(card_id)
	if bool(outcome.get("need_evict", false)):
		_show_evict_choice(card_id, outcome.get("candidates", []))
		return
	if not bool(outcome.get("blocked", false)):
		var level_text := model.describe_at_scale(_scale, card_id)
		if level_text != "":
			_set_hint(level_text, Color("#FFD54F"))
	_refresh()


## 槽满：让玩家选挤掉谁（挤掉链卡，链就断）
func _show_evict_choice(card_id: String, candidates: Array) -> void:
	_clear_evict_choice()
	_set_hint(_copy_text(["evict_prompt"], "位置满了：{card} 要进来，挤掉哪张？") \
		.replace("{card}", model._card_name(card_id)), Color("#FFD54F"))
	evict_row.visible = true
	for raw_slot in candidates:
		var slot_id := str(raw_slot)
		var btn := _slim_button(_copy_text(["evict_button"], "挤掉：{card}") \
			.replace("{card}", model._card_name(slot_id)), 240.0)
		btn.pressed.connect(func():
			model.play_with_evict(card_id, slot_id)
			_clear_evict_choice()
			_refresh())
		evict_row.add_child(btn)
	var cancel := _slim_button("算了，不出这张", 240.0)
	cancel.pressed.connect(func():
		_clear_evict_choice()
		_refresh())
	evict_row.add_child(cancel)


func _clear_evict_choice() -> void:
	for child in evict_row.get_children():
		evict_row.remove_child(child)
		child.queue_free()
	evict_row.visible = false


func _on_settle_pressed() -> void:
	if not _started:
		return
	var summary := model.settle_round()
	if bool(summary.get("finished", false)):
		var result := model.result()
		var chains: Array = result["chains"]
		_set_hint("8 回合结束：分数 %d · 屏障 %d · 凑齐链条 %s" % [
			int(result["score"]), int(result["barrier"]),
			"，".join(PackedStringArray(chains)) if not chains.is_empty() else "无",
		], Color("#FFD54F"))
		_started = false
		_show_presets()
	else:
		model.start_round()
		_refresh()


func _on_scale_pressed() -> void:
	_scale = (_scale + 1) % 4
	_refresh()


# ───────────────────────── 排版（全部按 §3 坐标表，1:1 设计像素） ─────────────────────────


## 手牌行：两种状态高度不同（270 / 185），所以由这里显式给行框，不靠 VBox 的 separation 推
func _place_hand_row(y: float, height: float) -> void:
	hand_box.position = Vector2(SAFE_X0, y)
	hand_box.size = Vector2(SAFE_X1 - SAFE_X0, height)


func _clear_cards() -> void:
	for child in hand_box.get_children():
		hand_box.remove_child(child)
		child.queue_free()


## 卡面底图：1:1 放置，纹理尺寸 == 控件尺寸，四边 margin 全 0（不做九宫格拉伸）
func _card_box(path: String) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	if ResourceLoader.exists(path):
		sb.texture = load(path)
	sb.texture_margin_left = 0.0
	sb.texture_margin_top = 0.0
	sb.texture_margin_right = 0.0
	sb.texture_margin_bottom = 0.0
	sb.content_margin_left = 0.0
	sb.content_margin_right = 0.0
	sb.content_margin_top = 0.0
	sb.content_margin_bottom = 0.0
	return sb


## 顶栏窄按钮的 slim 木牌：BtnSkin 的 70px 九宫格比按钮本身还宽，四边 margin 归零、
## 整张 302×48 直接缩到 200×56 / 180×56，破烂木口才不会被九宫格拉直。
func _slim_skin(btn: Button) -> void:
	var files := {
		"normal": "btn_slim_normal.png",
		"hover": "btn_slim_hover.png",
		"pressed": "btn_slim_pressed.png",
	}
	for state in files.keys():
		var sb := StyleBoxTexture.new()
		var path: String = "res://assets/art/ui/buttons/" + str(files[state])
		if ResourceLoader.exists(path):
			sb.texture = load(path)
		sb.texture_margin_left = 0.0
		sb.texture_margin_top = 0.0
		sb.texture_margin_right = 0.0
		sb.texture_margin_bottom = 0.0
		sb.content_margin_left = 10.0
		sb.content_margin_right = 10.0
		sb.content_margin_top = 8.0
		sb.content_margin_bottom = 8.0
		btn.add_theme_stylebox_override(str(state), sb)
	btn.add_theme_font_size_override("font_size", 20)   # 飘带按钮字号 17 → 20，上下留白 8
	btn.add_theme_stylebox_override("focus", btn.get_theme_stylebox("hover"))
	btn.add_theme_stylebox_override("disabled", btn.get_theme_stylebox("normal"))
	# 文字色沿用 BtnSkin（米字 + 深描边）——对照 mock 的顶栏就是「白字压深边」。
	# 只调 17 号 Regular 压在这块浅木上仍然发灰：改粗体 + 3px 描边才立得住（表 §3.1 也写的是 Bold）。
	btn.add_theme_font_override("font", FONT_SANS_BOLD)
	btn.add_theme_color_override("font_color", Color("#F5EBD8"))
	btn.add_theme_color_override("font_hover_color", Color("#FFF6E2"))
	btn.add_theme_color_override("font_pressed_color", Color("#E4D2AE"))
	btn.add_theme_color_override("font_focus_color", Color("#FFF6E2"))
	btn.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.88))
	btn.add_theme_constant_override("outline_size", 3)


## 五态贴图：normal / hover / press / selected / disabled（focus 借 hover，不换语汇）
func _card_button(card_size: Vector2, prefix: String) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = card_size
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.size_flags_vertical = Control.SIZE_SHRINK_END
	btn.flat = false
	btn.focus_mode = Control.FOCUS_ALL
	btn.clip_text = false
	btn.add_theme_stylebox_override("normal", _card_box(TEXTURE_DIR + prefix + "_normal.png"))
	btn.add_theme_stylebox_override("hover", _card_box(TEXTURE_DIR + prefix + "_hover.png"))
	btn.add_theme_stylebox_override("pressed", _card_box(TEXTURE_DIR + prefix + "_press.png"))
	btn.add_theme_stylebox_override("focus", _card_box(TEXTURE_DIR + prefix + "_hover.png"))
	btn.add_theme_stylebox_override("disabled", _card_box(TEXTURE_DIR + prefix + "_disabled.png"))
	return btn


## 卡面文字：Label 只负责画字（鼠标穿透），宽度按刻槽内缩，放不下先降 1 号字，绝不打省略号
## 断行自己算（按像素宽度 + 避头尾），不用 Label 的 autowrap——autowrap 会把最小宽度顶回去，
## 上一版就是这样让「油糖路线」的说明横着冲出牌面的。
func _put_label(parent: Control, text: String, font: Font, spec: Dictionary, width: float,
		ink: Color, edge: Color, bold_outline: bool) -> Label:
	var px := int(spec.get("px", 18))
	var max_lines := int(spec.get("max_lines", 1))
	var min_px := int(spec.get("min_px", px))
	var usable := width
	var box_h := float(spec.get("h", 24.0))
	var spacing := float(spec.get("spacing", 0.0)) * float(px)
	var lines: PackedStringArray = _wrap(text, font, px, usable)
	var guard := 0
	while guard < 40:
		guard += 1
		var line_h := maxf(1.0, font.get_height(px) + spacing)
		var cap := maxi(1, mini(max_lines, int(floor(box_h / line_h))))
		if lines.size() <= cap or px <= min_px:
			break
		px -= 1
		lines = _wrap(text, font, px, usable)
	var lab := Label.new()
	lab.add_theme_font_override("font", font)
	lab.add_theme_font_size_override("font_size", px)
	if spec.has("spacing"):
		lab.add_theme_constant_override("line_spacing", int(round(spacing)))
	lab.add_theme_color_override("font_color", ink)
	if bold_outline:
		lab.add_theme_color_override("font_outline_color", edge)
		lab.add_theme_constant_override("outline_size", 1)
	lab.position = Vector2(float(spec.get("x", 0.0)), float(spec.get("y", 0.0)))
	lab.size = Vector2(usable, box_h)
	lab.autowrap_mode = TextServer.AUTOWRAP_OFF
	lab.clip_text = false
	lab.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(lab)
	lab.text = "\n".join(lines)          # 主题覆盖先落、文案最后给：否则最小尺寸按默认字号算死
	lab.size = Vector2(usable, box_h)   # 入树后 Label 会按最小尺寸回弹一次，这里再钉一遍
	return lab


## 按像素宽度断行（不是按字数），并守避头尾：
## 收尾标点不许落行首（带上前一个字一起下来），开引号/开括号不许留行尾（推到下一行）。
func _wrap(text: String, font: Font, px: int, width: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var cur := ""
	for i in text.length():
		var ch := text.substr(i, 1)
		if ch == "\n":
			lines.append(cur)
			cur = ""
			continue
		if cur == "":
			cur = ch
			continue
		if font.get_string_size(cur + ch, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > width:
			if NO_LINE_START.contains(ch) and cur.length() > 1:
				# 标点不许落行首：把上一个字一起带下去
				var carry := cur.substr(cur.length() - 1, 1)
				lines.append(cur.substr(0, cur.length() - 1))
				cur = carry + ch
			else:
				lines.append(cur)
				cur = ch
		else:
			cur += ch
	if cur != "":
		lines.append(cur)
	# 开引号/开括号不许留行尾
	for i in range(lines.size() - 1):
		var ln := lines[i]
		while ln.length() > 0 and NO_LINE_END.contains(ln.substr(ln.length() - 1, 1)):
			lines[i + 1] = ln.substr(ln.length() - 1, 1) + lines[i + 1]
			ln = ln.substr(0, ln.length() - 1)
		lines[i] = ln
	return lines


## 断行 + 不留孤字：尾行只剩一个字时，从上一行借一个字下来（美术 11-01：右对齐断出「么群落。」那种孤行读起来是坏的）
func _wrap_no_orphan(text: String, font: Font, px: int, width: float) -> PackedStringArray:
	var lines := _wrap(text, font, px, width)
	if lines.size() >= 2 and lines[lines.size() - 1].length() == 1:
		var prev := lines[lines.size() - 2]
		if prev.length() >= 3:
			lines[lines.size() - 2] = prev.substr(0, prev.length() - 1)
			lines[lines.size() - 1] = prev.substr(prev.length() - 1, 1) + lines[lines.size() - 1]
	return lines


## 路线铜牌：牌名 36 Serif / 说明 20 / 份额 18，全部阴刻（暗字 + 1px 受光边）
func _route_card(data: Dictionary) -> Button:
	var btn := _card_button(ROUTE_CARD, "route_card")
	var name_spec := ROUTE_NAME.duplicate()
	name_spec["w"] = ROUTE_TEXT_W
	_put_label(btn, str(data.get("name", "")), FONT_SERIF, name_spec, ROUTE_TEXT_W, INK_ROUTE, EDGE_ROUTE, true)
	var desc_spec := ROUTE_DESC.duplicate()
	desc_spec["w"] = ROUTE_TEXT_W
	_put_label(btn, str(data.get("desc", "")), FONT_SANS_BOLD, desc_spec, ROUTE_TEXT_W, INK_ROUTE_DESC, EDGE_ROUTE, true)
	var share_spec := ROUTE_SHARE.duplicate()
	share_spec["w"] = ROUTE_TEXT_W
	_put_label(btn, _shares_line(data.get("shares", {})), FONT_SANS_BOLD, share_spec, ROUTE_TEXT_W,
		INK_ROUTE_SHARE, EDGE_ROUTE, true)
	return btn


## 手牌纸卡：卡名 22 / 说明 16 / 归属菌 15（浅底深墨，不用浅字）
func _hand_card(card_id: String, card: Dictionary, hidden: bool, exhausted: bool) -> Button:
	var btn := _card_button(HAND_CARD, "hand_card")
	btn.disabled = exhausted
	var name_text := "？暗牌" if hidden else str(card.get("name", card_id))
	var desc_text := "（盲打风险自负）" if hidden else str(card.get("text_micro", ""))
	var species_text := "翻明全部手牌（−1 出牌数）" if card_id == "__reveal" else _species_name(str(card.get("species", "")))
	var ink := INK_REVEAL if card_id == "__reveal" else INK_HAND
	var desc_ink := INK_REVEAL_DESC if card_id == "__reveal" else INK_HAND_DESC
	if card_id == "__reveal":
		name_text = "采样"
	if hidden:
		btn.modulate = Color(0.45, 0.45, 0.45)
	# 三段垂直居中（美术 11-01：标题贴顶、正文与来源之间空档大、下部 40% 空）
	# 先按最终字号量出行高，再算整块高度 → 顶边 = (牌高 − 内容高) / 2，段间距 12 / 8。
	var name_px := int(HAND_NAME["px"])
	var name_lines := _wrap(name_text, FONT_SANS_BOLD, name_px, HAND_TEXT_W)
	var name_h := float(FONT_SANS_BOLD.get_height(name_px) + _line_spacing(HAND_NAME)) * float(name_lines.size())
	var desc_px := int(HAND_DESC["px"])
	var desc_lines := _wrap(desc_text, FONT_SANS, desc_px, HAND_TEXT_W)
	while desc_lines.size() > int(HAND_DESC["max_lines"]) and desc_px > int(HAND_DESC["min_px"]):
		desc_px -= 1
		desc_lines = _wrap(desc_text, FONT_SANS, desc_px, HAND_TEXT_W)
	var desc_h := float(FONT_SANS.get_height(desc_px) + _line_spacing(HAND_DESC)) * float(desc_lines.size())
	var sp_px := int(HAND_SPECIES["px"])
	var sp_h := float(FONT_SANS.get_height(sp_px) + _line_spacing(HAND_SPECIES))
	var total := name_h + HAND_GAP_NAME + desc_h + HAND_GAP_DESC + sp_h
	var top := maxf(14.0, (HAND_CARD.y - total) * 0.5)
	var name_spec := {"x": HAND_NAME["x"], "y": top, "px": name_px, "h": name_h, "spacing": 0.0}
	_put_label(btn, name_text, FONT_SANS_BOLD, name_spec, HAND_TEXT_W, ink, Color(0, 0, 0, 0), false)
	var desc_spec := {"x": HAND_DESC["x"], "y": top + name_h + HAND_GAP_NAME, "px": desc_px,
		"h": desc_h, "min_px": int(HAND_DESC["min_px"]), "max_lines": int(HAND_DESC["max_lines"])}
	_put_label(btn, desc_text, FONT_SANS, desc_spec, HAND_TEXT_W, desc_ink, Color(0, 0, 0, 0), false)
	var sp_spec := {"x": HAND_SPECIES["x"], "y": top + name_h + HAND_GAP_NAME + desc_h + HAND_GAP_DESC,
		"px": sp_px, "h": sp_h, "spacing": 0.0}
	_put_label(btn, species_text, FONT_SANS, sp_spec, HAND_TEXT_W, INK_HAND_SPECIES, Color(0, 0, 0, 0), false)
	return btn


## 挤牌行按钮：slim 木牌，240×56
func _slim_button(text: String, min_w: float) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(min_w, 56)
	BtnSkin.apply(b, "slim")
	return b


## 份额行：「丁丁 25%  双歧 25%  阿拟 25%  大埃 25%」（species id 一律换中文名）
func _shares_line(shares: Dictionary) -> String:
	var parts: PackedStringArray = []
	for key in shares.keys():
		parts.append("%s %.0f%%" % [_species_name(str(key)), float(shares[key]) * 100.0])
	return "  ".join(parts)


## species id → 中文名（数据里 cfg.species 已给映射，查不到就把 id 原样返回）
func _species_name(species_id: String) -> String:
	for raw in cfg.get("species", []):
		var item: Dictionary = raw
		if str(item.get("id", "")) == species_id:
			return str(item.get("name", species_id))
	return species_id


## 记录板文案：模型只出「事件名 + 变量」（model.log_events），模板一律取
## data/colony_log_copy.json 的 events，不在引擎里拼句子。模板缺键才退回 model.combo_log 的旧串，
## 保证 copy 文件少一个键也不会打出空行。
func _log_lines() -> PackedStringArray:
	var out := PackedStringArray()
	var events: Array = model.log_events
	if events.is_empty():
		out.append(_copy_text(["empty_logs", "no_chain"], "还没接上过一条链——先产底物，再上工人"))
		return out
	for i in range(maxi(0, events.size() - 5), events.size()):
		var ev: Dictionary = events[i]
		var vars: Dictionary = ev.get("vars", {})
		var tpl := _copy_text(["events", str(ev.get("event", ""))], "")
		if tpl == "":
			out.append(str(model.combo_log[i]) if i < model.combo_log.size() else "")
			continue
		for key in vars.keys():
			tpl = tpl.replace("{%s}" % str(key), str(vars[key]))
		out.append(tpl)
	return out


## 日志配色：「接上 / 稳了」两种连锁行用琥珀，其余用米色正文
func _log_bbcode(lines: PackedStringArray) -> String:
	var out: PackedStringArray = []
	for line in lines:
		var ink := LOG_CHAIN_INK if (line.begins_with("接上") or line.begins_with("稳了")) else LOG_INK
		out.append("[color=#%s]%s[/color]" % [ink.to_html(false), line])
	return "\n".join(out)
