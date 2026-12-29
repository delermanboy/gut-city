extends Control
## 三桥调度（第二章 BridgeBalance）：每回合 4 个调度点 + SCFA 技能，免疫桥要留在 40–70 带内。
## 数值/阈值/技能/事件全读 chapter2.json；视觉状态节点名对外固定，供 QA 断言。
##
## 2026-11-01 换皮：石台 / 拉杆三档 / 铜牌 / 蜡印语言（坐标见 docs/art/三桥换皮-实装坐标表-v1.md）。
## 只换外观与控件形态：玩法数值、回合推进、信号名与连接一律未动。
##
## 关于 `BtnSkin.apply_over_art(...)`（拉杆 ×3、结算蜡印、继续石条、菌牌）：
##   来源：14:24 外部改动带上来的，不是换皮时新加的；职责只有三件——
##   ① 键盘焦点描边环（美术切图没有 focus 态）② disabled 压暗轮询 ③ 按下音效确认。
##   **它不换贴图**（normal/hover/pressed 三态仍由本文件的 _wire_button 管）。

const CHAPTER2_SCRIPT := "res://data/chapter2.json"
## 美术坐标表按 1920×1080 设计，逻辑视口是 1280×720（canvas_items 拉伸）→ 坐标与字号统一 ×2/3
const ART_SCALE := 2.0 / 3.0
## 四个技能均分不挤左边；垂直位置仍用设计稿的 y = 840。
const PLAQUE_BAND := Vector2(120.0, 1500.0)
const PLAQUE_W := 300.0
const PLAQUE_H := 107.0
const PLAQUE_GAP := 60.0
const PLAQUE_SLOTS_Y := 840.0
##   · 字色走「浅字 + 深描边」——铜面是中亮度，深字永远要更亮的边来撑，浅字深边在任何亮度下都稳；
##     菌名/标题 #F5EBD8，数值 #FFD9A0，描边统一 2px #2A1608。
##   · 文字块的中心 = 牌面中心（不是基线、不是顶对齐）。做法：标签框给满整块牌高 + vertical_alignment=CENTER。
const PLAQUE_FONT := preload("res://assets/fonts/NotoSerifSC-Bold.otf")
const INK_NAME := Color("#F5EBD8")
const INK_COST := Color("#FFD9A0")
const INK_OUTLINE := Color("#2A1608")
## 描边 2 逻辑像素（≈3 设计像素）：按 2×2/3 取整会掉到 1，缩放后等于没有，所以直接给 2
const INK_OUTLINE_SIZE := 2
## 越界时的数值：仍是浅色系（深色在铜面上看不见），压成暖警示色
const INK_DANGER := Color("#FFB79A")
const LEVER_KEYS: Array[String] = ["barrier", "immune", "brain"]
## 按下时贴图下沉量：设计稿 3px（1920 空间）→ 逻辑 2px
const PRESS_SINK := 3.0 * ART_SCALE

# ── 三桥警戒条（免疫档位）────────────────────────────────────────
## 数据：data/chapter2.json → gameplay.bridge_balance_intro.visual_thresholds.immune_rail
##   代码里**不写死任何像素**，134/99/77 那组只给美术核对。
##   三段分界与反噬线同样只认数据：segments[].t0/t1、overload_mark.t。
## 槽的物理位置在素材里（不是数据）：对 bridge_warn_rail.png 的 alpha 空腔做泛洪量得，
##   槽近端 → 远端 = (0.186, 0.642) → (0.882, 0.382)，槽轴 9.72°。存比例，三种槽宽通用。
const RAIL_TEX := "res://assets/art/ui/bridge_warn_rail.png"
const SLIDE_TEX := "res://assets/art/ui/bridge_warn_slide.png"
const SLOT_NEAR := Vector2(0.186, 0.642)
const SLOT_FAR := Vector2(0.882, 0.382)
## 免疫桥桥面落点（1920 设计坐标）：**已改由数据给**（immune_rail.rect）。
## 之前两版（桥拱上方 y=196 悬空、拉杆下方 y=648 压住机械基座）实拍都不对，
const RAIL_ORIGIN := Vector2(818.0, 648.0)   # 仅作缺数据时的日志参照，不参与绘制
const RAIL_W := 168.0
const SLIDE_H_RATIO := 0.46      # 滑块高 = 槽框高 × 该比例

var _rail_frame: Control = null
var _rail_slide: TextureRect = null

@export var lever_up_tex: Texture2D
@export var lever_mid_tex: Texture2D
@export var lever_down_tex: Texture2D
@export var plaque_tex: Texture2D
@export var plaque_hover_tex: Texture2D
@export var plaque_press_tex: Texture2D
@export var seal_tex: Texture2D
@export var seal_hover_tex: Texture2D
@export var seal_press_tex: Texture2D
@export var bar_tex: Texture2D
@export var bar_hover_tex: Texture2D
@export var bar_press_tex: Texture2D

@onready var title_label: Label = $TitleLabel
@onready var points_label: Label = $PointsLabel
@onready var weather_name: Label = $WeatherPlaque/WeatherName
@onready var weather_sub: Label = $WeatherPlaque/WeatherSub
@onready var event_name: Label = $EventPlaque/EventName
@onready var event_text: Label = $EventPlaque/EventText
@onready var settle_btn: Button = $SettleBtn
@onready var continue_btn: Button = $ContinueBtn
@onready var plaques_box: Control = $Plaques
@onready var env_tint: ColorRect = $EnvTint
@onready var seep: ColorRect = $Weather/Seep
@onready var breach: ColorRect = $Weather/Break
@onready var rain: ColorRect = $Weather/Rain
@onready var visual_state_node: BridgeVisualState = $VisualState

var model := BridgeBalanceModel.new()
var visual_state: Dictionary = {}
var _levers: Dictionary = {}
var _plaque_views: Dictionary = {}
var _lever_values: Dictionary = {}
var _finished := false
var colony_note := ""


func _ready() -> void:
	_levers = {
		"barrier": $Levers/Barrier,
		"immune": $Levers/Immune,
		"brain": $Levers/Brain,
	}
	for lever_key in LEVER_KEYS:
		(_levers[lever_key] as Button).pressed.connect(_on_lever_pressed.bind(lever_key))
		BtnSkin.apply_over_art(_levers[lever_key] as Button)
	# 蜡印 / 石栏按钮：美术三态已有，补 focus 描边与 disabled 压暗
	BtnSkin.apply_over_art(settle_btn)
	BtnSkin.apply_over_art(continue_btn)
	_wire_button(settle_btn, seal_tex, seal_hover_tex, seal_press_tex)
	_wire_button(continue_btn, bar_tex, bar_hover_tex, bar_press_tex)
	settle_btn.pressed.connect(_on_settle_pressed)
	continue_btn.pressed.connect(_on_continue_pressed)

	var chapter := DialogueData.load_file(CHAPTER2_SCRIPT)
	var gameplay: Dictionary = chapter.get_section("gameplay")
	var key := "bridge_balance_intro"
	if not gameplay.has(key):
		_fail("找不到 bridge_balance 配置")
		return
	var cfg: Dictionary = gameplay[key]
	model.setup(cfg, cfg.get("visual_thresholds", {}))
	# 菌群名单产物 → 三桥初始值（GDD v4 · A 项）：空名单加成为 0，与原数值逐位一致
	var colony_bonus := GameState.colony_bonus()
	model.values["barrier"] = clampi(int(model.values.get("barrier", 50)) + int(round(colony_bonus["barrier"])), 0, 100)
	model.values["immune"] = clampi(int(model.values.get("immune", 50)) + int(round(colony_bonus["immune"])), 0, 100)
	colony_note = "名单加成：屏障 +%d · 免疫 +%d（名单 %d 种）" % [
		int(round(colony_bonus["barrier"])), int(round(colony_bonus["immune"])), GameState.colony_alive().size()]
	title_label.text = str(cfg.get("title", "三桥调度"))
	_build_lever_values()
	_build_warn_rail()
	_build_ability_plaques()
	_refresh()
	# 名单加成写进 flags（E2E/城志可断言「初始值随 roster 变化」）
	GameState.flags["bridge_colony_bonus"] = {
		"barrier": int(round(GameState.colony_bonus()["barrier"])),
		"immune": int(round(GameState.colony_bonus()["immune"])),
		"alive": GameState.colony_alive(),
	}


## 菌牌（技能牌）：设计稿给的三块位置只够 3 个技能，技能数由 chapter2.json 决定；
## 数量不为 3 时在同一条前立面带上均分，不压到蜡印与继续条。
func _build_ability_plaques() -> void:
	var count := model.abilities.size()
	if count == 0:
		return
	var slots: Array[Vector2] = []
	var pw := PLAQUE_W
	var band_w := PLAQUE_BAND.y - PLAQUE_BAND.x
	var gap := PLAQUE_GAP
	var total := float(count) * pw + float(count - 1) * gap
	if total > band_w:
		gap = maxf(8.0, (band_w - float(count) * pw) / float(maxi(count - 1, 1)))
		total = float(count) * pw + float(count - 1) * gap
		if total > band_w:
			pw = (band_w - 8.0 * float(count - 1)) / float(count)
			gap = 8.0
			total = float(count) * pw + float(count - 1) * gap
	var start_x := PLAQUE_BAND.x + (band_w - total) * 0.5
	for i in count:
		slots.append(Vector2(start_x + float(i) * (pw + gap), PLAQUE_SLOTS_Y))
	var ph := PLAQUE_H
	for i in count:
		var data: Dictionary = model.abilities[i]
		var ability_id := str(data.get("id", ""))
		var slot := slots[i]
		var btn := Button.new()
		btn.name = "Ability_%s" % ability_id
		btn.flat = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		var empty := StyleBoxEmpty.new()
		for state in ["normal", "hover", "pressed", "disabled", "focus"]:
			btn.add_theme_stylebox_override(state, empty)
		btn.position = slot * ART_SCALE
		btn.size = Vector2(pw, ph) * ART_SCALE
		plaques_box.add_child(btn)
		# 美术给了三态贴图，键盘焦点这两态是缺的：补描边环 + disabled 压暗（不换贴图）
		btn.focus_mode = Control.FOCUS_ALL
		BtnSkin.apply_over_art(btn)

		var view := TextureRect.new()
		view.name = "View"
		view.texture = plaque_tex
		view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		view.stretch_mode = TextureRect.STRETCH_SCALE
		view.mouse_filter = Control.MOUSE_FILTER_IGNORE
		view.size = btn.size
		btn.add_child(view)

		# 铜牌铭文：菌名在左、数值在右，两个框都给满整块牌高 → 两行字天然落在牌面中线上
		_add_ink_text(btn, str(data.get("name", ability_id)), 24.0, INK_NAME,
			Vector2((-118.0 + PLAQUE_W * 0.5) * ART_SCALE, 0.0),
			Vector2(196.0 * ART_SCALE, PLAQUE_H * ART_SCALE), HORIZONTAL_ALIGNMENT_LEFT)
		_add_ink_text(btn, str(int(data.get("cost", 0))), 30.0, INK_COST,
			Vector2((100.0 + PLAQUE_W * 0.5 - 110.0) * ART_SCALE, 0.0),
			Vector2(110.0 * ART_SCALE, PLAQUE_H * ART_SCALE), HORIZONTAL_ALIGNMENT_RIGHT)

		btn.pressed.connect(_on_ability_pressed.bind(ability_id))
		_wire_button(btn, plaque_tex, plaque_hover_tex, plaque_press_tex)
		_plaque_views[ability_id] = {"button": btn, "view": view, "cost": int(data.get("cost", 0))}


## 铜牌文字：一层浅字 + 2px 深描边，标签框给满整块牌高并垂直居中。
## 之前的文字只占牌面上半部（Label 默认顶对齐），这里靠 vertical_alignment 居中修正。
func _add_ink_text(parent: Control, text: String, design_size: float, color: Color,
		pos: Vector2, box: Vector2, align: HorizontalAlignment) -> Label:
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = align
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_override("font", PLAQUE_FONT)
	lbl.add_theme_font_size_override("font_size", int(round(design_size * ART_SCALE)))
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", INK_OUTLINE)
	lbl.add_theme_constant_override("outline_size", INK_OUTLINE_SIZE)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.position = pos
	lbl.size = box
	parent.add_child(lbl)
	return lbl


## 三桥数值：美术表没给数字位，但策划口径是「数值刻在金属上」（免数字面板）。
## 做法：每根拉杆的石座正面压一枚小铜牌（150×60 设计稿），写「屏障 55」——台面上只留铜牌语言，
## 不再有浮在空中的裸数字，也不许用霓虹色。要撤掉只删这一个函数与 _refresh 里那两行。
func _build_lever_values() -> void:
	var centers := {"barrier": 368.0, "immune": 902.0, "brain": 1323.0}
	var names := {"barrier": "屏障", "immune": "免疫", "brain": "脑轴"}
	var w := 150.0
	var h := 60.0
	for lever_key in LEVER_KEYS:
		var plate := TextureRect.new()
		plate.name = "ValuePlate_%s" % lever_key
		plate.texture = plaque_tex
		plate.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		plate.stretch_mode = TextureRect.STRETCH_SCALE
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.size = Vector2(w, h) * ART_SCALE
		# 浮在台面上：原来底边压在凹槽前沿（前沿 y=800）被咬掉一截，整块上移 26 让底边露出来。
		# 底边 = 830 − 26 = 804，正好过前沿 4px；左右仍与拉杆同心。
		plate.position = Vector2((float(centers[lever_key]) - w * 0.5) * ART_SCALE, (830.0 - 26.0 - h) * ART_SCALE)
		$Levers.add_child(plate)

		_add_ink_text(plate, str(names[lever_key]), 20.0, INK_NAME,
			Vector2(12.0 * ART_SCALE, 0.0), Vector2(70.0 * ART_SCALE, h * ART_SCALE),
			HORIZONTAL_ALIGNMENT_LEFT)
		# 数值也用同一套：浅金 + 深描边，框给满 60 高 → 落在牌面中线上
		var value_label := _add_ink_text(plate, "0", 24.0, INK_COST,
			Vector2(70.0 * ART_SCALE, 0.0), Vector2(66.0 * ART_SCALE, h * ART_SCALE),
			HORIZONTAL_ALIGNMENT_RIGHT)
		_lever_values[lever_key] = value_label


## 按钮三态：悬停换 _hover、按下换 _press 并下沉 3px（设计稿像素），移出/抬起换回；disabled 变灰不隐藏。
func _wire_button(btn: Button, tex_n: Texture2D, tex_h: Texture2D, tex_p: Texture2D) -> void:
	var view: TextureRect = btn.get_node("View")
	btn.set_meta("tex_n", tex_n)
	btn.set_meta("tex_h", tex_h)
	btn.set_meta("tex_p", tex_p)
	btn.set_meta("base_y", view.position.y)
	btn.mouse_entered.connect(_on_btn_hover.bind(btn, true))
	btn.mouse_exited.connect(_on_btn_hover.bind(btn, false))
	btn.button_down.connect(_on_btn_down.bind(btn))
	btn.button_up.connect(_on_btn_up.bind(btn))


func _on_btn_hover(btn: Button, hovered: bool) -> void:
	if btn.disabled:
		return
	var view: TextureRect = btn.get_node("View")
	view.texture = btn.get_meta("tex_h") if hovered else btn.get_meta("tex_n")
	view.position.y = float(btn.get_meta("base_y"))


func _on_btn_down(btn: Button) -> void:
	if btn.disabled:
		return
	var view: TextureRect = btn.get_node("View")
	view.texture = btn.get_meta("tex_p")
	view.position.y = float(btn.get_meta("base_y")) + PRESS_SINK


func _on_btn_up(btn: Button) -> void:
	var view: TextureRect = btn.get_node("View")
	view.texture = btn.get_meta("tex_n")
	view.position.y = float(btn.get_meta("base_y"))


func _apply_button_state(btn: Button) -> void:
	var view: TextureRect = btn.get_node("View")
	view.texture = btn.get_meta("tex_n")
	view.position.y = float(btn.get_meta("base_y"))
	btn.modulate = Color(0.55, 0.55, 0.58, 1) if btn.disabled else Color(1, 1, 1, 1)


## 拉杆：点一下往下拨一档（花 1 点）；点数用完或拨到顶时，再点就把杆拨回来（退点）。
func _on_lever_pressed(lever_key: String) -> void:
	if _finished:
		return
	if model.allocate(lever_key, 1):
		# 先出声再刷读数：反过来的话先看到数字跳、后听到声，像两个不相干的事件。
		# 映射（barrier/immune/brain → 三个不同音源）收在 AudioManager 里，这里不写 if/else。
		AudioManager.play_bridge_delta(lever_key)
		_refresh()
		return
	if int(model.allocations.get(lever_key, 0)) > 0:
		model.allocate(lever_key, -1)
		AudioManager.play_bridge_delta(lever_key)
		_refresh()


func _on_ability_pressed(ability_id: String) -> void:
	if _finished:
		return
	model.use_ability(ability_id)
	_refresh()


func _on_settle_pressed() -> void:
	if _finished:
		return
	var summary := model.settle_round()
	if bool(summary["finished"]):
		_finish()
	else:
		model.start_round()
		_refresh()


func _finish() -> void:
	_finished = true
	var result := model.result()
	GameState.apply_effects(result["effects"])
	GameState.unlock_achievement("three_bridges")
	if bool(result["success"]):
		GameState.unlock_achievement("bridge_steady")
	GameState.log_choice("gameplay:bridge_balance_intro",
		"三桥结算：屏障 %d / 免疫 %d / 脑轴 %d（%s）" % [
			int(model.values.get("barrier", 0)), int(model.values.get("immune", 0)),
			int(model.values.get("brain", 0)), "达标" if bool(result["success"]) else "未达标"])
	# 章末评级 + 不可逆断代（GDD v4 · E 项）：评级不到 A 就折掉名单里最弱的一支
	var rating := ChapterRating.evaluate(
		1 if bool(result["success"]) else 0, 1,
		GameState.mistake_kinds().size(), model.points_left, maxi(1, model.points_total))
	GameState.flags["bridge_rating"] = rating
	var grade := str(rating.get("grade", ""))
	if grade != "S" and grade != "A":
		var weakest := GameState.colony_weakest()
		if weakest != "" and GameState.colony_extinct(weakest, "三桥评级 %s" % grade):
			GameState.flags["bridge_extinct"] = weakest
	GameState.save_game()
	_finish_note = "三桥结算：%s。%s" % ["达标" if bool(result["success"]) else "未达标", str(result.get("note", ""))]
	continue_btn.disabled = false
	_refresh()


var _finish_note := ""


func _refresh() -> void:
	visual_state = model.visual_state()
	points_label.text = "第 %d 回合 · 点数 %d" % [model.round, model.points_left]
	# 天气牌（左）：本回合事件名 + 效果摘要；事件牌（右）：事件正文
	weather_name.text = str(model.event.get("name", "今夜"))
	weather_sub.text = _finish_note if _finish_note != "" else _effects_summary(model.event.get("effects", {}))
	event_name.text = "事件：%s" % str(model.event.get("name", "—"))
	event_text.text = str(model.event.get("text", ""))
	# 拉杆三档：0 → 上、1 → 中、≥2 → 下
	for lever_key in LEVER_KEYS:
		var parts := int(model.allocations.get(lever_key, 0))
		var tex := lever_up_tex
		if parts >= 2:
			tex = lever_down_tex
		elif parts == 1:
			tex = lever_mid_tex
		var knob := _levers[lever_key] as Button
		(knob.get_node("View") as TextureRect).texture = tex
		knob.modulate = Color(1, 1, 1, 1)
		# 刻在石座上的数值：越界转红（和旧进度条的判定口径一致）
		var value := int(model.values.get(lever_key, 0))
		var danger := false
		match lever_key:
			"barrier":
				danger = value < int(model.thresholds.get("barrier_seep", 40))
			"immune":
				danger = value > int(model.thresholds.get("immune_overload", 80)) or value < int(model.thresholds.get("immune_low", 40))
			"brain":
				danger = value < int(model.thresholds.get("brain_dim", 40))
		var value_label: Label = _lever_values[lever_key]
		value_label.text = str(value)
		value_label.add_theme_color_override("font_color", INK_DANGER if danger else INK_COST)
	# 菌牌（技能）：SCFA 不够 / 冷却中 / 本局结束 → disabled（变灰不隐藏）
	for ability_id in _plaque_views.keys():
		var entry: Dictionary = _plaque_views[ability_id]
		var data := model._find_ability(ability_id)
		var btn: Button = entry["button"]
		btn.disabled = int(model.cooldowns.get(ability_id, 0)) > 0 or model.scfa < int(data.get("cost", 0)) or _finished
		_apply_button_state(btn)
	settle_btn.disabled = _finished
	_apply_button_state(settle_btn)
	continue_btn.disabled = not _finished
	_apply_button_state(continue_btn)
	_place_rail_slide()
	_apply_visuals()


## 事件效果摘要：「屏障 −7 · 免疫 +2」这种短语，没有效果就写「本轮结算前」
func _effects_summary(effects: Variant) -> String:
	if typeof(effects) != TYPE_DICTIONARY:
		return "本轮结算前"
	var labels := {"barrier": "屏障", "immune": "免疫", "brain": "脑轴", "scfa": "SCFA"}
	var parts: Array[String] = []
	for raw_key in (effects as Dictionary).keys():
		var effect_key := str(raw_key)
		var amount := float((effects as Dictionary)[raw_key])
		if labels.has(effect_key):
			parts.append("%s %s%d" % [labels[effect_key], "+" if amount > 0.0 else "−", int(abs(amount))])
	if parts.is_empty():
		return "本轮结算前"
	return " · ".join(parts)


## 三桥视觉信号：渗水 / 破门 / 雨幕 / 环境色调（换皮后不再有六色巡逻块）
## ================= 三桥警戒条：滑块 / 三段分界 / 反噬线，三处全从数据取 =================
func _rail_cfg() -> Dictionary:
	var vt: Dictionary = model.thresholds
	var rail: Variant = vt.get("immune_rail", {})
	return rail if typeof(rail) == TYPE_DICTIONARY else {}


## 滑块位置（槽长比例 0..1）：按数据 slot_from..slot_to 归一，不写死分母。
func _rail_t() -> float:
	var rail := _rail_cfg()
	var a := float(rail.get("slot_from", 0))
	var b := float(rail.get("slot_to", 100))
	if is_equal_approx(a, b):
		return 0.0
	return clampf((float(model.values.get("immune", 0)) - a) / (b - a), 0.0, 1.0)


func _build_warn_rail() -> void:
	var rail := _rail_cfg()
	var segs: Array = rail.get("segments", [])
	if rail.is_empty() or segs.is_empty():
		push_warning("[三桥] visual_thresholds.immune_rail 缺失或没有 segments，警戒条不建（不猜数）")
		return
	# 数据里没有 rect（美术师还没量）→ 干脆不画，绝不把猜的坐标留在画面上。
	var raw: Variant = rail.get("rect", null)
	if typeof(raw) != TYPE_ARRAY or (raw as Array).size() != 4:
		print_verbose("[三桥] immune_rail.rect 未给，警戒条暂不落位（等美术师的桥栏矩形）")
		return
	var rect_arr: Array = raw
	var rr := Rect2(float(rect_arr[0]), float(rect_arr[1]), float(rect_arr[2]), float(rect_arr[3]))
	var frame := Control.new()
	frame.name = "WarnRail"
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.position = rr.position * ART_SCALE
	frame.size = rr.size * ART_SCALE
	add_child(frame)
	_rail_frame = frame

	var rail_tex := TextureRect.new()
	rail_tex.texture = load(RAIL_TEX)
	rail_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rail_tex.stretch_mode = TextureRect.STRETCH_SCALE
	rail_tex.size = frame.size
	rail_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(rail_tex)

	# 三段分界：只刻下唇的浅痕；反噬线更深更宽（0.80 那道沟）——轻重差本身就是信息
	for s in segs:
		var t1 := float((s as Dictionary).get("t1", 0.0))
		if t1 > 0.0 and t1 < 1.0:
			_add_rail_mark(t1, 1.5, Color(0.04, 0.03, 0.02, 0.55))
	var over: Dictionary = rail.get("overload_mark", {})
	if not over.is_empty():
		_add_rail_mark(float(over.get("t", 0.0)), 3.5, Color(0.02, 0.015, 0.01, 0.86))

	var slide := TextureRect.new()
	slide.name = "WarnSlide"
	slide.texture = load(SLIDE_TEX)
	slide.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	slide.stretch_mode = TextureRect.STRETCH_SCALE
	var sh := frame.size.y * SLIDE_H_RATIO
	slide.size = Vector2(sh * (287.0 / 311.0), sh)
	slide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(slide)
	_rail_slide = slide


## 槽轴上的点（槽框局部像素坐标）：比例从素材量得，像素由本函数现算
func _rail_point(t: float) -> Vector2:
	return SLOT_NEAR.lerp(SLOT_FAR, clampf(t, 0.0, 1.0)) * _rail_frame.size


## 垂直于槽轴的一道刻痕：位置只认数据给的 t
func _add_rail_mark(t: float, width_px: float, color: Color) -> void:
	if _rail_frame == null:
		return
	var p := _rail_point(t)
	var axis := ((SLOT_FAR - SLOT_NEAR) * _rail_frame.size).normalized()
	var perp := Vector2(-axis.y, axis.x)
	var half := _rail_frame.size.y * 0.17
	var line := Line2D.new()
	line.points = PackedVector2Array([p - perp * half, p + perp * half])
	line.width = width_px
	line.default_color = color
	line.antialiased = true
	_rail_frame.add_child(line)


func _place_rail_slide() -> void:
	if _rail_frame == null or _rail_slide == null:
		return
	_rail_slide.position = (_rail_point(_rail_t()) - _rail_slide.size * 0.5).round()


## 给门禁/探针读的现算值（不含任何硬编码像素）
func rail_debug() -> Dictionary:
	var rail := _rail_cfg()
	var over: Dictionary = rail.get("overload_mark", {})
	var segs: Array = rail.get("segments", [])
	var bounds: Array = []
	for s in segs:
		var d: Dictionary = s
		bounds.append({"id": str(d.get("id", "")), "name": str(d.get("name", "")), "t0": float(d.get("t0", 0.0)), "t1": float(d.get("t1", 0.0))})
	return {
		"immune": int(model.values.get("immune", 0)),
		"t": _rail_t(),
		"bounds": bounds,
		"overload_t": float(over.get("t", -1.0)),
		"overload_value": int(over.get("value", -1)),
		"slide_pos": _rail_slide.position if _rail_slide != null else Vector2.ZERO,
		"rail_size": _rail_frame.size if _rail_frame != null else Vector2.ZERO,
	}


func _apply_visuals() -> void:
	if visual_state_node != null:
		visual_state_node.apply(visual_state)
	seep.visible = bool(visual_state.get("seep", false))
	breach.visible = bool(visual_state.get("break", false))
	var brain := int(visual_state.get("brain", 0))
	rain.modulate.a = clampf(0.4 + (1.0 - brain / 100.0) * 1.4, 0.0, 1.8)
	env_tint.color = Color(0.02, 0.03, 0.06, 0.0).lerp(Color(0.01, 0.02, 0.05, 0.35), clampf(1.0 - brain / 100.0, 0.0, 1.0))
	var pp := get_node_or_null("/root/PostProcess")
	if pp != null and pp.has_method("set_mood"):
		pp.set_mood(0.30 + (1.0 - brain / 100.0) * 0.2, Color("#1B2A4A"))


func _on_continue_pressed() -> void:
	var back := GameState.pending_return_node
	GameState.pending_return_node = ""
	if back == "":
		SceneRouter.goto_title()
		return
	GameState.node_id = back
	GameState.save_game()
	SceneRouter.goto_story()


func _fail(message: String) -> void:
	push_error("[三桥] " + message)
	title_label.text = "玩法配置缺失"
	weather_name.text = "玩法配置缺失"
	weather_sub.text = message
	event_name.text = ""
	event_text.text = message
	settle_btn.disabled = true
	continue_btn.disabled = false
	_finished = true
