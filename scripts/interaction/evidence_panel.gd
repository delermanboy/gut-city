class_name EvidencePanel
extends Control
## 证据推理组件：给若干证据卡，玩家挑出「能支持这条结论」的那张。
## 教学点：相关性 ≠ 因果——错误选项给反例说明，选错可以再选，但会留下记录。
##
## 数据契约（节点字段 evidence，见 docs/tech/interaction_format.md）：
## {
##   "claim": "要判断的结论（一句话）",
##   "prompt": "哪条证据能支持这个结论？",
##   "cards": [
##      {"id": "e1", "text": "……", "supports": true},
##      {"id": "e2", "text": "……", "supports": false, "rebuttal": "这是相关性，没有因果方向"},
##      {"id": "e3", "text": "……", "supports": false, "rebuttal": "体外实验，不能直接外推到人"}
##   ],
##   "on_done": "c1_xxxx",
##   "wrong_limit": 3
## }

signal solved(wrong_attempts: int, card_id: String)
signal wrong_pick(card_id: String, rebuttal: String)

const CARD_W := 320.0
const CARD_H := 300.0

var cfg: Dictionary = {}
var wrong_attempts := 0
var wrong_limit := 3
var _done := false

var _claim: Label
var _prompt: Label
var _rebuttal: Label
var _cards_box: HBoxContainer
var _wrong_label: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	_claim = Label.new()
	_claim.name = "Claim"
	_claim.position = Vector2(90, 70)
	_claim.size = Vector2(1100, 56)
	_claim.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_claim.add_theme_font_size_override("font_size", 24)
	_claim.add_theme_color_override("font_color", Palette.WARN)
	add_child(_claim)

	_prompt = Label.new()
	_prompt.name = "Prompt"
	_prompt.position = Vector2(90, 132)
	_prompt.size = Vector2(1100, 40)
	_prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_prompt.add_theme_font_size_override("font_size", 20)
	_prompt.add_theme_color_override("font_color", Palette.MICRO_TEXT)
	add_child(_prompt)

	_cards_box = HBoxContainer.new()
	_cards_box.name = "Cards"
	_cards_box.position = Vector2(90, 200)
	_cards_box.add_theme_constant_override("separation", 30)
	add_child(_cards_box)

	_rebuttal = Label.new()
	_rebuttal.name = "Rebuttal"
	_rebuttal.position = Vector2(90, 530)
	_rebuttal.size = Vector2(1100, 60)
	_rebuttal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rebuttal.add_theme_font_size_override("font_size", 19)
	_rebuttal.add_theme_color_override("font_color", Palette.MICRO_HARMFUL)
	add_child(_rebuttal)

	_wrong_label = Label.new()
	_wrong_label.name = "WrongCount"
	_wrong_label.position = Vector2(90, 610)
	_wrong_label.add_theme_font_size_override("font_size", 17)
	_wrong_label.add_theme_color_override("font_color", Color("#78909C"))
	add_child(_wrong_label)


func setup(data: Dictionary) -> void:
	# 兼容两种字段口径：策划规格用 conclusion / is_correct / explain / kind，早期草稿用 claim / supports / rebuttal
	cfg = data
	wrong_attempts = 0
	_done = false
	wrong_limit = int(data.get("wrong_limit", 3))
	_claim.text = str(data.get("conclusion", data.get("claim", "")))
	_prompt.text = str(data.get("prompt", "哪条证据能支持这个结论？先盲选，选完才亮证据类型"))
	_rebuttal.text = ""
	_update_wrong_label()
	for child in _cards_box.get_children():
		child.queue_free()
	var index := 0
	for raw_card in data.get("cards", []):
		if typeof(raw_card) != TYPE_DICTIONARY:
			continue
		var card: Dictionary = raw_card
		var normalized := {
			"id": str(card.get("id", "e%d" % index)),
			"text": str(card.get("text", "")),
			"supports": bool(card.get("is_correct", card.get("supports", false))),
			"kind": str(card.get("kind", "")),
			"rebuttal": str(card.get("explain", card.get("rebuttal", ""))),
		}
		var btn := Button.new()
		btn.name = "Evidence_%s" % normalized["id"]
		btn.custom_minimum_size = Vector2(CARD_W, CARD_H)
		btn.size = Vector2(CARD_W, CARD_H)
		btn.text = str(normalized["text"])
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.add_theme_font_size_override("font_size", 17)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(_on_card_pressed.bind(normalized))
		_cards_box.add_child(btn)
		index += 1


func _on_card_pressed(card: Dictionary) -> void:
	if _done:
		return
	var card_id := str(card.get("id", ""))
	if bool(card.get("supports", false)):
		_done = true
		# 选完才亮证据类型（先盲选后揭示）
		var kind_label := _kind_text(str(card.get("kind", "")))
		_rebuttal.text = "✓ 证据成立%s：%s" % [("（%s）" % kind_label) if kind_label != "" else "", str(card.get("text", ""))]
		_rebuttal.add_theme_color_override("font_color", Color("#B8E62E"))
		AudioManager.play_sfx("success")
		solved.emit(wrong_attempts, card_id)
		return
	wrong_attempts += 1
	var rebuttal := str(card.get("rebuttal", "这条证据支持不了这个结论。"))
	# 驳回行不带「✗」：主字体没有 U+2717，写进字里就是豆腐块；而「✓」有——两个一凑
	# 就是半边字半边方框（队规 11-01：勾叉一律出图）。驳回的读法靠两件事：
	# 红字（MICRO_HARMFUL）+ 文案本身是「支持不了…」这种否定句。
	_rebuttal.text = rebuttal
	_rebuttal.add_theme_color_override("font_color", Palette.MICRO_HARMFUL)
	AudioManager.play_sfx("error")
	wrong_pick.emit(card_id, rebuttal)
	_update_wrong_label()
	if wrong_attempts >= wrong_limit:
		# 不卡死玩家：错到上限就给出正确答案并放行，但把「你错过几次」记进结算
		for child in _cards_box.get_children():
			var btn := child as Button
			if btn == null:
				continue
			btn.disabled = true
			if btn.name.contains(_correct_id()):
				btn.modulate = Color(0.72, 0.9, 0.18, 0.9)
		_done = true
		_rebuttal.text = "先记住这条：%s" % _correct_text()
		_rebuttal.add_theme_color_override("font_color", Palette.WARN)
		solved.emit(wrong_attempts, _correct_id())


func _correct_id() -> String:
	for raw_card in cfg.get("cards", []):
		if typeof(raw_card) == TYPE_DICTIONARY and bool((raw_card as Dictionary).get("is_correct", (raw_card as Dictionary).get("supports", false))):
			return str((raw_card as Dictionary).get("id", ""))
	return ""


func _kind_text(kind: String) -> String:
	match kind:
		"support":
			return "支持性证据"
		"association":
			return "只是相关"
		"counter":
			return "反例／边界"
	return ""


func _correct_text() -> String:
	for raw_card in cfg.get("cards", []):
		if typeof(raw_card) == TYPE_DICTIONARY and bool((raw_card as Dictionary).get("supports", false)):
			return str((raw_card as Dictionary).get("text", ""))
	return ""


func _update_wrong_label() -> void:
	_wrong_label.text = "选错 %d 次（上限 %d）" % [wrong_attempts, wrong_limit]
