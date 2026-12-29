extends Control
## 洪水恢复（第三章玩法）：12 回合调度 + 漏点补丁拖拽 + 第 6 回合外援抉择。
## 数值全读 data/flood_builder.json；结局按规则判定后写回 GameState（stats.diversity / stats.recovery / flags.used_probiotic）。
## 入口：剧情 action: gameplay + gameplay_id=flood_recovery（SceneRouter 分流）。

const CHAPTER3_SCRIPT := "res://data/chapter3.json"
const FLOOD_BUILDER := "res://data/flood_builder.json"
## 补丁卡语义色（美术 §7）：黏液补丁青绿 / 紧密连接贴片蓝 / 巡逻支援益生绿
const PATCH_ACCENTS := {
	"patch_mucus": "#7FE8D8",
	"patch_tight": "#4EC9E8",
	"patch_patrol": "#B8E62E",
}

var model := FloodRecoveryModel.new()
var _rows: Dictionary = {}
var _patch_layer: DragDropPanel
var _patch_stage: Control
var _choice_layer: Control
var _hud: Control
var _water_value: Label
var _water_dots_box: HBoxContainer
var _water_dots: Array[ColorRect] = []
var _leak_label: Label
var _leak_tween: Tween
var _finished := false

var _title_label: Label
var _stats_label: Label
var _event_name: Label
var _event_text: Label
var _log_label: Label
var _round_label: Label
var _settle_btn: Button
var _continue_btn: Button


func _ready() -> void:
	_build_ui()
	var cfg := _load_config()
	if cfg.is_empty() or not model.setup(cfg):
		_fail("找不到 flood_builder.json 或配置为空")
		return
	_apply_colony()
	_title_label.text = model.title
	_build_action_rows()
	_begin_round()


## 菌群名单 → 洪水开局（GDD v4 · A 项）：名单还剩几种菌，决定这一晚的底子。
## 空名单（老存档/中性）加成为 0，start_keys 的 30/0/70 与原来逐位一致。
func _apply_colony() -> void:
	var bonus := GameState.colony_bonus()
	var alive := GameState.colony_alive()
	var diversity_bonus := float(bonus["diversity"])
	var recovery_bonus := float(bonus["recovery"])
	model.diversity = clampf(model.diversity + diversity_bonus, 0.0, model.diversity_cap)
	model.recovery = clampf(model.recovery + recovery_bonus, 0.0, 100.0)
	GameState.flags["flood_colony"] = {
		"alive": alive,
		"diversity_bonus": diversity_bonus,
		"recovery_bonus": recovery_bonus,
	}
	if not alive.is_empty():
		model.logs.append("名单里的 %d 种菌还接得住：恢复 +%d、多样性 +%d" % [
			alive.size(), int(round(recovery_bonus)), int(round(diversity_bonus))])


func _load_config() -> Dictionary:
	var chapter := DialogueData.load_file(CHAPTER3_SCRIPT)
	var gameplay: Dictionary = chapter.get_section("gameplay")
	var entry: Variant = gameplay.get("flood_recovery", {})
	if typeof(entry) == TYPE_DICTIONARY:
		var builder_path := str((entry as Dictionary).get("builder", ""))
		if builder_path != "":
			var path := "res://" + builder_path
			if FileAccess.file_exists(path):
				var f := FileAccess.open(path, FileAccess.READ)
				var parsed: Variant = JSON.parse_string(f.get_as_text())
				f.close()
				if typeof(parsed) == TYPE_DICTIONARY:
					return parsed
	# 兜底：直接把 entry 当配置（策划若内联配置也不崩）
	return entry if typeof(entry) == TYPE_DICTIONARY else {}


# ---------------- UI ----------------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = Color("#0B1220")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	# HUD 单独一层：拖拽补丁时整层隐藏，避免和补丁界面互相压字
	_hud = Control.new()
	_hud.name = "Hud"
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)

	_title_label = Label.new()
	_title_label.position = Vector2(40, 24)
	_title_label.add_theme_font_size_override("font_size", 28)
	_title_label.add_theme_color_override("font_color", Palette.MICRO_TEXT)
	_hud.add_child(_title_label)

	_stats_label = Label.new()
	_stats_label.position = Vector2(40, 64)
	_stats_label.add_theme_font_size_override("font_size", 19)
	_stats_label.add_theme_color_override("font_color", Color("#90A4AE"))
	_hud.add_child(_stats_label)

	_round_label = Label.new()
	_round_label.position = Vector2(620, 24)
	_round_label.add_theme_font_size_override("font_size", 22)
	_round_label.add_theme_color_override("font_color", Palette.WARN)
	_hud.add_child(_round_label)

	# 漏点状态：未补时闪红，补上转绿（玩家得看得见「水还在渗」）
	_leak_label = Label.new()
	_leak_label.position = Vector2(620, 62)
	_leak_label.add_theme_font_size_override("font_size", 19)
	_leak_label.add_theme_color_override("font_color", Palette.BADGE_A)
	_hud.add_child(_leak_label)

	var card := Panel.new()
	card.position = Vector2(40, 104)
	card.size = Vector2(760, 96)
	var card_style := StyleBoxFlat.new()
	card_style.bg_color = Color(0.05, 0.08, 0.13, 0.92)
	card_style.border_color = Color("#4EC9E8")
	card_style.set_border_width_all(1)
	card_style.set_corner_radius_all(8)
	card_style.content_margin_left = 16.0
	card_style.content_margin_top = 12.0
	card.add_theme_stylebox_override("panel", card_style)
	_hud.add_child(card)

	_event_name = Label.new()
	_event_name.position = Vector2(16, 12)
	_event_name.add_theme_font_size_override("font_size", 20)
	_event_name.add_theme_color_override("font_color", Color("#4EC9E8"))
	card.add_child(_event_name)

	_event_text = Label.new()
	_event_text.position = Vector2(16, 44)
	_event_text.size = Vector2(720, 44)
	_event_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_event_text.add_theme_font_size_override("font_size", 18)
	_event_text.add_theme_color_override("font_color", Palette.MICRO_TEXT)
	card.add_child(_event_text)

	_log_label = Label.new()
	_log_label.position = Vector2(840, 260)
	_log_label.size = Vector2(400, 320)
	_log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_log_label.add_theme_font_size_override("font_size", 17)
	_log_label.add_theme_color_override("font_color", Color("#B0BEC5"))
	_hud.add_child(_log_label)

	# 右列：水位压力大数字 + 调度点点阵（回合数只留在右上，不重复显示）
	var water_panel := Panel.new()
	water_panel.position = Vector2(840, 104)
	water_panel.size = Vector2(400, 136)
	var water_style := StyleBoxFlat.new()
	water_style.bg_color = Color(0.05, 0.08, 0.13, 0.92)
	water_style.border_color = Color("#4EC9E8")
	water_style.set_border_width_all(1)
	water_style.set_corner_radius_all(8)
	water_panel.add_theme_stylebox_override("panel", water_style)
	_hud.add_child(water_panel)
	var water_title := Label.new()
	water_title.position = Vector2(16, 10)
	water_title.text = "本回合水位压力"
	water_title.add_theme_font_size_override("font_size", 17)
	water_title.add_theme_color_override("font_color", Color("#90A4AE"))
	water_panel.add_child(water_title)
	_water_value = Label.new()
	_water_value.position = Vector2(16, 30)
	_water_value.size = Vector2(120, 56)
	_water_value.text = "0"
	_water_value.add_theme_font_size_override("font_size", 44)
	_water_value.add_theme_color_override("font_color", Palette.WARN)
	water_panel.add_child(_water_value)
	var points_title := Label.new()
	points_title.position = Vector2(150, 10)
	points_title.text = "调度点"
	points_title.add_theme_font_size_override("font_size", 17)
	points_title.add_theme_color_override("font_color", Color("#90A4AE"))
	water_panel.add_child(points_title)
	_water_dots_box = HBoxContainer.new()
	_water_dots_box.position = Vector2(150, 44)
	_water_dots_box.add_theme_constant_override("separation", 10)
	water_panel.add_child(_water_dots_box)
	for i in 4:
		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(22, 22)
		dot.size = Vector2(22, 22)
		dot.color = Color("#4EC9E8")
		_water_dots_box.add_child(dot)
		_water_dots.append(dot)

	_settle_btn = Button.new()
	_settle_btn.name = "SettleBtn"
	_settle_btn.text = "结束回合"
	_settle_btn.position = Vector2(40, 630)
	_settle_btn.custom_minimum_size = Vector2(220, 56)
	_settle_btn.size = Vector2(220, 56)
	_settle_btn.add_theme_font_size_override("font_size", 22)
	_settle_btn.pressed.connect(_on_settle_pressed)
	_hud.add_child(_settle_btn)
	BtnSkin.apply(_settle_btn, "primary")

	_continue_btn = Button.new()
	_continue_btn.name = "ContinueBtn"
	_continue_btn.text = "回到菌城"
	_continue_btn.position = Vector2(280, 630)
	_continue_btn.custom_minimum_size = Vector2(220, 56)
	_continue_btn.size = Vector2(220, 56)
	_continue_btn.add_theme_font_size_override("font_size", 22)
	_continue_btn.visible = false
	_continue_btn.pressed.connect(_on_continue_pressed)
	_hud.add_child(_continue_btn)
	BtnSkin.apply(_continue_btn, "secondary")


func _build_action_rows() -> void:
	for i in FloodRecoveryModel.ACTION_ORDER.size():
		var action_id: String = FloodRecoveryModel.ACTION_ORDER[i]
		var spec: Dictionary = model.actions.get(action_id, {})
		var y := 224.0 + i * 66.0
		var name_label := Label.new()
		name_label.position = Vector2(40, y + 8)
		name_label.size = Vector2(140, 32)
		name_label.text = str(spec.get("name", action_id))
		name_label.add_theme_font_size_override("font_size", 20)
		name_label.add_theme_color_override("font_color", Palette.MICRO_TEXT)
		_hud.add_child(name_label)
		var value_label := Label.new()
		value_label.position = Vector2(190, y + 8)
		value_label.size = Vector2(120, 32)
		value_label.text = "0 点"
		value_label.add_theme_font_size_override("font_size", 20)
		value_label.add_theme_color_override("font_color", Color("#4EC9E8"))
		_hud.add_child(value_label)
		var plus := Button.new()
		plus.name = "Plus_%s" % action_id
		plus.text = "+"
		plus.position = Vector2(330, y)
		plus.custom_minimum_size = Vector2(52, 44)
		plus.size = Vector2(52, 44)
		plus.add_theme_font_size_override("font_size", 22)
		plus.pressed.connect(_on_allocate.bind(action_id, 1))
		_hud.add_child(plus)
		BtnSkin.apply(plus, "slim")
		var minus := Button.new()
		minus.name = "Minus_%s" % action_id
		minus.text = "−"
		minus.position = Vector2(392, y)
		minus.custom_minimum_size = Vector2(52, 44)
		minus.size = Vector2(52, 44)
		minus.add_theme_font_size_override("font_size", 22)
		minus.pressed.connect(_on_allocate.bind(action_id, -1))
		_hud.add_child(minus)
		BtnSkin.apply(minus, "slim")
		var hint := Label.new()
		hint.position = Vector2(460, y + 10)
		hint.size = Vector2(340, 30)
		hint.text = _action_hint(action_id, spec)
		hint.add_theme_font_size_override("font_size", 16)
		hint.add_theme_color_override("font_color", Color("#78909C"))
		_hud.add_child(hint)
		_rows[action_id] = {"value": value_label, "plus": plus, "minus": minus, "hint": hint}


func _action_hint(action_id: String, spec: Dictionary) -> String:
	match action_id:
		"drain":
			return "本回合要盖住水位压力 %d" % model.drain_demand
		"wall":
			return "恢复 +%d／点" % int(spec.get("recovery_per_point", 0))
		"forage":
			return "恢复 +%d／点，多样性 +%d／点" % [int(spec.get("recovery_per_point", 0)), int(spec.get("diversity_per_point", 0))]
		"signal":
			return "恢复 +%d／点%s" % [int(spec.get("recovery_per_point", 0)), "（本回合 ×2）" if model.signal_mult > 1 else ""]
	return ""


func _refresh() -> void:
	_stats_label.text = "健康 %d · 恢复 %d · 多样性 %d/%d%s" % [
		int(round(model.health)), int(round(model.recovery)), int(round(model.diversity)),
		int(round(model.diversity_cap)),
		" · 已用外援" if model.used_probiotic else "",
	]
	_round_label.text = "第 %d/%d 回合" % [min(model.round_index + 1, model.rounds), model.rounds]
	# 右列水情：水位压力大数字（未盖住=黄、盖住=绿）+ 剩余调度点点阵
	if _water_value != null:
		_water_value.text = str(model.drain_demand)
		var covered := model.allocated("drain") >= model.drain_demand
		_water_value.add_theme_color_override("font_color", Color("#B8E62E") if covered else Palette.WARN)
	for i in _water_dots.size():
		_water_dots[i].color = Color("#4EC9E8") if i < model.points_left else Color(0.19, 0.25, 0.31, 0.8)
	# 漏点状态一行：未补红字 + 呼吸，补上绿字
	if _leak_label != null:
		if not model.current_leak.is_empty() and not model.leak_patched:
			_leak_label.text = "⚠ %s：还在渗水" % str(model.current_leak.get("label", "漏点"))
			_leak_label.add_theme_color_override("font_color", Palette.MICRO_HARMFUL)
			if _leak_tween == null or not _leak_tween.is_valid():
				_leak_tween = create_tween().set_loops()
				_leak_tween.tween_property(_leak_label, "modulate:a", 1.0, 0.42).from(0.4)
				_leak_tween.tween_property(_leak_label, "modulate:a", 0.4, 0.42)
		else:
			if _leak_tween != null and _leak_tween.is_valid():
				_leak_tween.kill()
			_leak_tween = null
			_leak_label.modulate.a = 1.0
			if not model.current_leak.is_empty():
				_leak_label.text = "✓ %s：补上了" % str(model.current_leak.get("label", "漏点"))
				_leak_label.add_theme_color_override("font_color", Color("#B8E62E"))
			else:
				_leak_label.text = ""
	_event_name.text = str(model.current_event.get("name", "平静的一天")) if not model.current_event.is_empty() else "平静的一天"
	_event_text.text = str(model.current_event.get("text", "水位在退，按自己的节奏修。")) if not model.current_event.is_empty() else "水位在退，按自己的节奏修。"
	for action_id in _rows.keys():
		var row: Dictionary = _rows[action_id]
		(row["value"] as Label).text = "%d 点" % model.allocated(action_id)
		(row["plus"] as Button).disabled = _finished or model.points_left <= 0
		(row["minus"] as Button).disabled = _finished or model.allocated(action_id) <= 0
		# 提示随回合更新（水位压力/信号加成都是每回合变的）
		var hint_label: Label = row["hint"]
		hint_label.text = _action_hint(action_id, model.actions.get(action_id, {}))
		if action_id == "drain":
			# 硬约束一眼可判：没盖住是黄，盖住了转绿
			var met := model.allocated("drain") >= model.drain_demand
			hint_label.add_theme_color_override("font_color", Color("#B8E62E") if met else Palette.WARN)
	var tail: Array = model.logs.slice(maxi(0, model.logs.size() - 10))
	_log_label.text = "\n".join(PackedStringArray(tail))


# ---------------- 回合流程 ----------------

func _begin_round() -> void:
	model.start_round()
	_refresh()
	if model.needs_probiotic_choice():
		_show_probiotic_choice()
	if not model.current_leak.is_empty():
		_show_patch_layer()


func _on_allocate(action_id: String, delta: int) -> void:
	if _finished:
		return
	if model.allocate(action_id, delta):
		_refresh()
		for action_id_key in _rows.keys():
			pass
		_event_text.text = str(_action_hint(action_id, model.actions.get(action_id, {})))


func _on_settle_pressed() -> void:
	if _finished:
		return
	if _patch_layer != null and is_instance_valid(_patch_layer):
		# 漏点还没补：先补完再结算
		return
	model.settle_round()
	_refresh()
	if model.finished:
		_finish_run()
		return
	_begin_round()


func _on_continue_pressed() -> void:
	var back := GameState.pending_return_node
	GameState.pending_return_node = ""
	if back == "":
		SceneRouter.goto_title()
		return
	GameState.node_id = back
	GameState.save_game()
	SceneRouter.goto_story()


func _finish_run() -> void:
	_finished = true
	_settle_btn.visible = false
	_continue_btn.visible = true
	_continue_btn.grab_focus()
	# 写回全局：终章结局页与 final_end 分支都读这几个值
	GameState.stats["diversity"] = model.diversity
	GameState.stats["recovery"] = model.recovery
	GameState.flags["used_probiotic"] = model.used_probiotic
	GameState.flags["ch3_branch"] = model.ending_id
	GameState.flags["flood_health"] = model.health
	_stats_label.text = "健康 %d · 恢复 %d · 多样性 %d · 结局：%s" % [
		int(round(model.health)), int(round(model.recovery)), int(round(model.diversity)), model.ending_id,
	]
	_refresh()


# ---------------- 漏点补丁（拖拽） ----------------

func _show_patch_layer() -> void:
	var data := model.patch_panel_data()
	if data.is_empty():
		return
	# 美术口径 §7：补丁卡左缘 6px 语义竖条，材料类型靠颜色预判
	var cards: Array = data.get("cards", [])
	var enriched: Array = []
	for raw_card in cards:
		if typeof(raw_card) != TYPE_DICTIONARY:
			continue
		var card: Dictionary = (raw_card as Dictionary).duplicate()
		if not card.has("accent"):
			card["accent"] = PATCH_ACCENTS.get(str(card.get("id", "")), "")
		enriched.append(card)
	data["cards"] = enriched
	# 补丁阶段整层盖住 HUD（拖拽面板是绝对定位的共享组件，叠着放会互相压字）
	if _hud != null:
		_hud.visible = false
	_patch_stage = Control.new()
	_patch_stage.name = "PatchStage"
	_patch_stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_patch_stage.z_index = 6
	add_child(_patch_stage)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.08, 0.94)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_patch_stage.add_child(shade)
	_patch_layer = DragDropPanel.new()
	_patch_layer.name = "PatchLayer"
	_patch_stage.add_child(_patch_layer)
	_patch_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_patch_layer.setup(data)
	_patch_layer.solved.connect(_on_patch_solved)
	# 允许「这回合先不修」：不逼玩家必须接住拖拽，代价照规矩扣（数据在 flood_builder.deltas）
	var skip := Button.new()
	skip.name = "SkipPatchBtn"
	skip.text = "这回合先不修（恢复 −3 / 健康 −2）"
	skip.position = Vector2(60, 600)
	skip.size = Vector2(360, 54)
	skip.add_theme_font_size_override("font_size", 18)
	skip.pressed.connect(_on_patch_skipped)
	_patch_stage.add_child(skip)


func _on_patch_skipped() -> void:
	_close_patch_stage(false)


func _on_patch_solved() -> void:
	_close_patch_stage(true)


func _close_patch_stage(patched: bool) -> void:
	if _patch_stage != null:
		_patch_stage.queue_free()
		_patch_stage = null
		_patch_layer = null
	if _hud != null:
		_hud.visible = true
	if patched:
		model.mark_leak_patched()
	_refresh()


# ---------------- 外援抉择 ----------------

func _show_probiotic_choice() -> void:
	var probiotic: Dictionary = model.cfg.get("probiotic_choice", {})
	# 抉择是模态的：把 HUD 收起来，别让下面的调度数字干扰判断
	if _hud != null:
		_hud.visible = false
	var layer := Control.new()
	layer.name = "ProbioticLayer"
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.z_index = 7
	add_child(layer)
	var shade := ColorRect.new()
	shade.color = Color(0.02, 0.04, 0.08, 0.72)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(shade)
	var panel := Panel.new()
	panel.position = Vector2(240, 190)
	panel.size = Vector2(800, 320)
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.13, 0.98)
	style.border_color = Color("#FFD54F")
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	panel.add_theme_stylebox_override("panel", style)
	layer.add_child(panel)
	var prompt := Label.new()
	prompt.position = Vector2(28, 24)
	prompt.size = Vector2(744, 90)
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt.text = str(probiotic.get("prompt", "外援递到手边，喝吗？"))
	prompt.add_theme_font_size_override("font_size", 21)
	prompt.add_theme_color_override("font_color", Palette.MICRO_TEXT)
	panel.add_child(prompt)
	var science := Label.new()
	science.position = Vector2(28, 120)
	science.size = Vector2(744, 60)
	science.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	science.text = "科学依据：" + str(probiotic.get("science", [])).replace("[", "").replace("]", "").replace("\"", "")
	science.add_theme_font_size_override("font_size", 17)
	science.add_theme_color_override("font_color", Color("#90A4AE"))
	panel.add_child(science)
	var accept: Dictionary = probiotic.get("accept", {})
	var decline: Dictionary = probiotic.get("decline", {})
	var accept_btn := Button.new()
	accept_btn.name = "AcceptBtn"
	accept_btn.text = str(accept.get("label", "喝：恢复 +15"))
	accept_btn.position = Vector2(28, 210)
	accept_btn.size = Vector2(360, 64)
	accept_btn.add_theme_font_size_override("font_size", 19)
	accept_btn.pressed.connect(_on_probiotic_answered.bind(true))
	panel.add_child(accept_btn)
	var decline_btn := Button.new()
	decline_btn.name = "DeclineBtn"
	decline_btn.text = str(decline.get("label", "不喝：让城自己长"))
	decline_btn.position = Vector2(412, 210)
	decline_btn.size = Vector2(360, 64)
	decline_btn.add_theme_font_size_override("font_size", 19)
	decline_btn.pressed.connect(_on_probiotic_answered.bind(false))
	panel.add_child(decline_btn)
	_choice_layer = layer


func _on_probiotic_answered(accept: bool) -> void:
	model.answer_probiotic(accept)
	if _choice_layer != null:
		_choice_layer.queue_free()
		_choice_layer = null
	if _hud != null:
		_hud.visible = true
	_refresh()


func _fail(message: String) -> void:
	push_error("[洪水恢复] " + message)
	_finished = true
	if _title_label != null:
		_title_label.text = "玩法配置缺失"
	if _event_text != null:
		_event_text.text = message
	if _settle_btn != null:
		_settle_btn.visible = false
	if _continue_btn != null:
		_continue_btn.visible = true
