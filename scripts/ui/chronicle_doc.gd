extends Control
## 城志 · 文牍风预览（GDD v4 §B + UI 设计系统 v2）
## 只做样例：不接管 scenes/Chronicle.tscn（正式场景等美术师 v2 版式定稿后一次落）。
## 数据全部来自 GameState.colony_report()；文案来自 data/ui_chronicle.json。
## 截图：同上加 --shot=docs/tech/shot-chronicle-doc.png

const UI_PATH := "res://data/ui_chronicle.json"

var _ui: Dictionary = {}
var _labels: Dictionary = {}
var _report: Dictionary = {}
var _shot_path := ""


func _ready() -> void:
	_ui = _load_ui()
	_labels = _ui.get("labels", {})
	var demo := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--demo":
			demo = true
		elif arg.begins_with("--shot="):
			_shot_path = arg.trim_prefix("--shot=")
	if demo:
		_seed_demo()
	_report = GameState.colony_report()
	DocPaper.attach(self)
	_build()
	if _shot_path != "":
		_shot()


func _load_ui() -> Dictionary:
	if not FileAccess.file_exists(UI_PATH):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(UI_PATH))
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _t(key: String, fallback: String = "") -> String:
	return str(_labels.get(key, fallback))


func _seed_demo() -> void:
	GameState.colony_reset()
	GameState.chapter_title = "第一章 油雨"
	GameState.colony_apply_meal({
		"fibers": {"inulin": 6, "beta_glucan": 4, "pectin": 2, "oil_drop": 3},
		"species": {"shuangqi": 6, "dingding": 8, "ani": 4, "daai": 3},
		"rounds": 3,
		"diversity_delta": 8,
	})
	GameState.log_mistake("immune_out_of_band", "免疫越界")
	GameState.colony_extinct("daai", "三桥评级 B")


func _shot() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var err := img.save_png(ProjectSettings.globalize_path(_shot_path))
	print("CHRONICLE_DOC_SHOT err=", err, " path=", _shot_path)
	get_tree().quit()


func _put(node: Control, pos: Vector2) -> Control:
	node.position = pos
	add_child(node)
	return node


func _build() -> void:
	var workers: Array = _report.get("workers", [])
	var alive: Array = []
	var gone: Array = []
	for w in workers:
		if bool((w as Dictionary).get("extinct", false)):
			gone.append(w)
		else:
			alive.append(w)
	var feeds: Array = _report.get("fed", [])
	var feed_total := 0
	for f in feeds:
		feed_total += int((f as Dictionary).get("times", 0))

	# —— 左侧 40%：编辑式大标题 + 数字当图形 ——
	_put(DocKit.column_label(_t("note", "复盘")), Vector2(40, 40))
	var chapter := GameState.chapter_title if GameState.chapter_title != "" else _t("title_fallback", "城志")
	_put(DocKit.title(chapter), Vector2(40, 72))
	_put(DocKit.rule(440), Vector2(40, 136))

	_put(DocKit.column_label("这一章"), Vector2(40, 168))
	_put(DocKit.number(str(feeds.size()), "种纤维上工", DocKit.INK), Vector2(40, 196))
	_put(DocKit.number(str(feed_total), "次投料", DocKit.INK_2), Vector2(40, 304))
	_put(DocKit.number(str(gone.size()), "支断代", DocKit.DANGER), Vector2(40, 412))
	_put(DocKit.note("断代不计入加成 · 名单带进下一章"), Vector2(40, 528))

	# —— 竖栏线（不用卡片分区）——
	_put(DocKit.rule(520, true), Vector2(520, 112))

	# —— 右侧 60%：名单横排 ——
	_put(DocKit.column_label("名单 · 谁上工，谁没撑住"), Vector2(560, 112))
	var rim_map: Dictionary = _ui.get("species_rim", {})
	var duty_map: Dictionary = _ui.get("species_duty", {})
	var entries: Array = []
	for w in workers:
		entries.append(w)
	entries.sort_custom(func(a, b): return int((a as Dictionary).get("fed", 0)) > int((b as Dictionary).get("fed", 0)))
	var x := 560.0
	for w in entries.slice(0, 4):
		var row: Dictionary = w
		var sid := str(row.get("id", ""))
		var extinct := bool(row.get("extinct", false))
		var tile := DocKit.specimen(Vector2(96, 96), "")
		var patch := ColorRect.new()
		patch.color = Color(str(rim_map.get(sid, "#8FA3B8")))
		patch.size = Vector2(84, 84)
		patch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		patch.modulate = Color(1, 1, 1, 0.28 if extinct else 0.55)
		tile.add_child(patch)
		if extinct:
			var crack := ColorRect.new()
			crack.color = DocKit.DANGER
			crack.size = Vector2(84, 2)
			crack.rotation_degrees = -28
			crack.position = Vector2(0, 48)
			crack.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile.add_child(crack)
		_put(tile, Vector2(x, 148))
		var name_color := DocKit.DANGER if extinct else DocKit.INK
		_put(DocKit.body(str(row.get("name", sid)), name_color), Vector2(x, 252))
		var sub_text := _t("extinct_tag") if extinct else ("%s %d" % [str(duty_map.get(sid, "上工")), int(row.get("fed", 0))])
		_put(DocKit.note(sub_text), Vector2(x, 280))
		x += 168.0

	# —— 断代墓志：整页唯一的情绪锚点 ——
	_put(DocKit.rule(680), Vector2(560, 336))
	if not gone.is_empty():
		var dead: Dictionary = gone[0]
		_put(DocKit.section(_t("extinct_tag") + " · " + str(dead.get("name", "")), DocKit.DANGER), Vector2(560, 352))
		_put(DocKit.number("0", "次上工", DocKit.DANGER, DocKit.SIZE_TITLE), Vector2(560, 392))
		var duty_text := _t("extinct_duty", "它本可以干的活：%s") % str(duty_map.get(str(dead.get("id", "")), ""))
		_put(DocKit.body(duty_text), Vector2(700, 404))
		_put(DocKit.note(_t("extinct_note")), Vector2(700, 436))
	else:
		_put(DocKit.body(_t("all_alive")), Vector2(560, 360))

	# —— 复述题：编号列表 + 细横线，不做卡片 ——
	_put(DocKit.column_label(_t("recap_title")), Vector2(560, 488))
	var y := 516.0
	var answered: Dictionary = GameState.flags.get("recap_answered", {})
	for i in (_ui.get("recap", []) as Array).size():
		var done := bool(answered.get(str(i), false))
		var idx_color := DocKit.DATA if done else DocKit.INK_2
		var idx := DocKit.note("%02d" % (i + 1), idx_color)
		_put(idx, Vector2(560, y + 2))
		_put(DocKit.body(str((_ui.get("recap", []) as Array)[i])), Vector2(600, y))
		var state_text := _t("recap_done") if done else _t("recap_pending")
		var state_color := DocKit.GAIN if done else DocKit.INK_2
		_put(DocKit.note(state_text, state_color), Vector2(1188, y + 2))
		_put(DocKit.rule(680), Vector2(560, y + 30))
		y += 40

	_put(DocKit.rule(1200), Vector2(40, 648))
	_put(DocKit.note(_t("footer_note")), Vector2(40, 660))
