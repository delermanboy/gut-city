extends Node
## 全局运行状态 + 存档。
## 所有跨场景数据（剧情位置、旗标、数值、选择记录）都经过这里，场景本身不持有状态。

signal stat_changed(key: String, value: float)
signal flag_changed(key: String, value: Variant)
signal choice_logged(entry: Dictionary)
signal achievement_unlocked(id: String, title: String)

const ACHIEVEMENTS_PATH := "res://data/achievements.json"

const SAVE_VERSION := 2
## 存档目录/默认路径不再写死成 user://saves：统一由 _save_root() 派生（见 _save_dir / default_save_path），
## 这样设了 DSH_SAVE_ROOT 的测试沙箱对「所有」写盘点生效，而不只是 slot_path()。

## 剧本路径：第一章由策划师交付到 res://data/chapter1.json；ch00 是技术示例剧本
const CHAPTER1_SCRIPT := "res://data/chapter1.json"
const SAMPLE_SCRIPT := "res://data/dialogue/ch00_intro.json"

## 数值口径（0-100）：balance=菌群平衡，barrier=肠道屏障，stress=压力负荷（高=差）
const DEFAULT_STATS := {
	"balance": 50.0,
	"barrier": 50.0,
	"stress": 30.0,
}
const STAT_LABELS := {
	"balance": "菌群平衡",
	"barrier": "肠道屏障",
	"stress": "压力负荷",
}

var flags: Dictionary = {}
var stats: Dictionary = DEFAULT_STATS.duplicate(true)

## 菌群名单（GDD v4 · A 项）：贯穿三章的底盘状态。
## **中性默认全空**——空名单时所有衍生加成恒为 0，三个玩法的数值与 v3 逐位一致，
## 这也是老存档（v1）迁移后行为不变的原因。
const DEFAULT_COLONY := {
	"slots": {},        # 生态位槽 id → 卡 id
	"species": {},      # 物种 id → {"strains": int, "fed": int}
	"fed_fibers": {},   # 纤维卡 id → 投料次数（城志用它讲「你喂了什么」）
	"extinct": [],      # 已断代物种 id（不可逆，跨章保留）
	"diversity": 0,     # 0-100；0 = 未参与
	"rounds_fed": 0,    # 已经历的投料回合数
	"extinctions": [],  # 断代记录：[{"species": id, "reason": str, "chapter": int}]
}
var colony: Dictionary = DEFAULT_COLONY.duplicate(true)

## 开场动画：按存档槽记录是否已播（meta，不随 reset_run 清空）；播完去哪由 opening_target 决定
var opening_seen: Dictionary = {}
var opening_target := "title"   # "title" = 重看（回标题） / "story" = 新游戏（进第一章）
var unlocked_cards: Dictionary = {}
var achievements: Dictionary = {}
var history: Array = []
var chapter_title: String = ""
var script_id: String = ""
var script_path: String = ""
var node_id: String = ""
var pending_return_node: String = ""
var pending_gameplay_id: String = ""
var pending_ending_id: String = ""
## 章末滚屏（ChapterPoints）播完要进的下一章路径；只在一次演出期间有效，不进存档
var pending_chapter_points_next: String = ""
var play_seconds: float = 0.0

## 测试可改写到临时路径，避免覆盖正式存档（初值也走 _save_root()，不再写死 user://saves）
var save_path: String = default_save_path()
## 三槽存档：1/2/3，当前槽位由标题页选择
var current_slot := 1
## 3 分钟体验包模式（不写正式存档进度，结束时回标题）
var trial_mode := false
var trial_cfg: Dictionary = {}
var trial_started_ms := 0
## 体验包计时阶段去重（first_input / first_feed / recite_done 各只打一次）。
## 必须挂在 GameState：Story 场景会被重建（进玩法再回来），阶段位不能跟着场景实例丢。
var trial_marks: Dictionary = {}
var startup_logged := false
var title_logged := false

## 冷启动顺序：工作室 logo（Splash）之后先进开场，开场播过（或从标题返回）就直接进标题
const TITLE_SCENE := "res://scenes/Title.tscn"
const OPENING_SCENE := "res://scenes/Opening.tscn"
const STORY_SCENE := "res://scenes/Story.tscn"


## Splash 之后进哪个场景：冷启动只过片头 → 直接标题。
func next_after_splash() -> String:
	return TITLE_SCENE


## 点「开始（新游戏）」之后去哪：该槽没看过开场 → 先播 Opening；看过 → 直接进第一章
func route_after_new_game() -> String:
	return STORY_SCENE if opening_seen_slot() else OPENING_SCENE


## 点「继续（读档）」之后去哪：永远直接进剧情，不播开场
func route_after_continue() -> String:
	return STORY_SCENE


## 开场动画是否已为这个存档槽播过（按槽记；继续读档不播）
func opening_seen_slot(slot: int = -1) -> bool:
	var key := str(slot if slot > 0 else current_slot)
	return bool(opening_seen.get(key, false))


func mark_opening_seen(slot: int = -1) -> void:
	var key := str(slot if slot > 0 else current_slot)
	opening_seen[key] = true
const TRIAL_PATH := "res://data/trial.json"


## 启动耗时埋点：等标题首帧真正画上屏幕再打一次。
## 协程挂在 autoload 上（不是标题场景），Robust 里反复换场景也不会把等待中的协程一起回收，
## 因此整个进程只会打印一次真实数值。headless 没有 frame_post_draw，只等一帧。
## 打点拆两段：READY_MS=UI 构建完的引擎耗时，STARTUP_MS=首帧可见时的时间。
func report_startup_visible(ready_ms: int, boot_ms: int = 0, mark: String = "title_visible") -> void:
	if startup_logged:
		return
	startup_logged = true
	_emit_startup_visible(ready_ms, boot_ms, mark)


## 标题首帧可见的第二行埋点：有开场动画时 STARTUP_MS 已经打在开场首帧，
## 这里再补一行 MARK=title_visible，QA 用它断言「开场 → 标题」真的走通（每进程仍只打一次）。
func report_title_visible(ready_ms: int, boot_ms: int = 0) -> void:
	if title_logged:
		return
	title_logged = true
	print("TITLE_MS=%d MARK=title_visible READY_MS=%d BOOT_MS=%d" % [
		Time.get_ticks_msec(), ready_ms, boot_ms,
	])


func _emit_startup_visible(ready_ms: int, boot_ms: int, mark: String) -> void:
	await get_tree().process_frame
	if DisplayServer.get_name() != "headless":
		# 窗口被遮挡/最小化时不保证出帧，最多等 60 帧（≈1s）兜底，避免这行永远打不出来
		var drawn := [false]
		RenderingServer.frame_post_draw.connect(func() -> void: drawn[0] = true, CONNECT_ONE_SHOT)
		var waited := 0
		while not drawn[0] and waited < 60:
			await get_tree().process_frame
			waited += 1
	print("STARTUP_MS=%d MARK=%s READY_MS=%d BOOT_MS=%d" % [
		Time.get_ticks_msec(), mark, ready_ms, boot_ms,
	])


## 存档根目录：测试专用开关。设了环境变量 DSH_SAVE_ROOT 就把全部存档落到该绝对路径，
## 发布版不设它 → 与原来一字不差（user://saves）。测试/门禁通过它避免污染玩家真实存档。
static func _save_root() -> String:
	var root := OS.get_environment("DSH_SAVE_ROOT")
	return root if root != "" else "user://saves"


## 存档目录：与 _save_root() 同源（原 SAVE_DIR 常量已删除，避免第二条硬编码路径）
static func _save_dir() -> String:
	return _save_root()


## 默认存档路径（槽 1）：与 _save_root() 同源（原 SAVE_PATH 常量已删除）
static func default_save_path() -> String:
	return "%s/slot1.json" % _save_root()


func slot_path(slot: int) -> String:
	return "%s/slot%d.json" % [_save_root(), clampi(slot, 1, 3)]


func select_slot(slot: int) -> void:
	current_slot = clampi(slot, 1, 3)
	save_path = slot_path(current_slot)


## 启动 3 分钟体验：读 trial.json，按体验起点开局（不进正式存档进度）
func start_trial() -> bool:
	if not FileAccess.file_exists(TRIAL_PATH):
		push_warning("缺少 data/trial.json，退回正常开局")
		start_new_run()
		return false
	var f := FileAccess.open(TRIAL_PATH, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		start_new_run()
		return false
	trial_cfg = parsed
	trial_mode = true
	trial_marks.clear()
	trial_started_ms = Time.get_ticks_msec()
	print("TRIAL_START=%d" % trial_started_ms)
	reset_run()
	script_path = CHAPTER1_SCRIPT
	script_id = "chapter1"
	node_id = str(trial_cfg.get("start_node", ""))
	chapter_title = str(trial_cfg.get("title", "3 分钟体验"))
	return true


func end_trial() -> void:
	trial_mode = false
	trial_cfg.clear()
	trial_marks.clear()


## 章节推进：保留图鉴解锁与成就，切到下一章数据
func start_chapter(path: String) -> bool:
	if not FileAccess.file_exists(path):
		push_warning("章节数据不存在：%s" % path)
		return false
	var kept_cards := unlocked_cards.duplicate(true)
	var kept_achievements := achievements.duplicate(true)
	# 跨章结转：先把上一章终态留住，reset_run 之后再按 CARRY_RULES 结回来
	var prev_stats := stats.duplicate(true)
	var is_first := script_path == ""
	reset_run()
	if not is_first:
		apply_chapter_carry(prev_stats)
	unlocked_cards = kept_cards
	achievements = kept_achievements
	script_path = path
	script_id = path.get_file().get_basename()
	node_id = ""
	# 第三章开局：洪水玩法三键按 flood_builder.start_keys 初始化（策划口径 30/0/70）
	if script_id == "chapter3":
		var start := flood_start_keys()
		for key in start.keys():
			stats[str(key)] = float(start[key])
	save_game()
	return true


## 跨章结转规则（GDD v4 A 条「菌群底盘贯穿三章」）：
## **数值全部来自 `data/carryover.json`，代码里不写字面量**（策划师 `docs/跨章结转规则-v1.md`，
##   结转值 = round(clamp(中性值 + (章末值 − 中性值) × factor, min, max))
## 为什么是 0.4 不是 0.5：0.5 会让第一章 good（64/61）以 57/56 进第二章，而第二章 good 门槛
## 就是 55/55——开局已经过线，后面怎么打都免死。0.4 后起点 56/54，卡在门口。
## 数据缺失时**退回不结转（老行为）并 push_warning**，不许静默改变玩法数值。
const CARRY_PATH := "res://data/carryover.json"

var _carry: Dictionary = {}


func carry_table() -> Dictionary:
	if not _carry.is_empty():
		return _carry
	if not FileAccess.file_exists(CARRY_PATH):
		push_warning("[Carryover] 缺 %s，退回不结转（上一章终值不带到下一章）" % CARRY_PATH)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CARRY_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("[Carryover] %s 解析失败，退回不结转" % CARRY_PATH)
		return {}
	_carry = parsed
	return _carry


func apply_chapter_carry(prev_stats: Dictionary) -> void:
	var table := carry_table()
	if table.is_empty():
		return
	var factor := float(table.get("factor", 0.0))
	var channels: Dictionary = table.get("channels", {})
	for key in channels.keys():
		var cfg: Dictionary = channels[key]
		var mode := str(cfg.get("mode", "pull"))
		if mode == "reset" or not prev_stats.has(key):
			continue
		var neutral := float(cfg.get("neutral", DEFAULT_STATS.get(key, 50.0)))
		var lo := float(cfg.get("min", 0.0))
		var hi := float(cfg.get("max", 100.0))
		var prev := clampf(float(prev_stats[key]), 0.0, 100.0)
		var carried := prev if mode == "keep" else roundf(neutral + (prev - neutral) * factor)
		stats[key] = clampf(carried, lo, hi)


## 洪水玩法起始三键：唯一数据源 flood_builder.json
func flood_start_keys() -> Dictionary:
	const PATH := "res://data/flood_builder.json"
	var fallback := {"health": 30.0, "recovery": 0.0, "diversity": 70.0}
	if not FileAccess.file_exists(PATH):
		return fallback
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return fallback
	var start: Variant = (parsed as Dictionary).get("start_keys", {})
	return start if typeof(start) == TYPE_DICTIONARY else fallback

## 失误账本（玩法深度规格 §3）：六类失误写这里，章末评级与复盘都读它
const MISTAKE_KINDS := {
	"missed_patch": "漏点未补",
	"latent_burst": "病原潜伏爆发",
	"immune_out_of_band": "免疫越带",
	"evidence_wrong": "证据选错",
	"no_sample": "全程未采样",
}
var mistake_log: Array = []


## 记一次失误（同一种失误只计一次上限由评级封底，不在这里去重）
func log_mistake(kind: String, detail: String = "") -> void:
	mistake_log.append({"kind": kind, "detail": detail, "chapter": script_id})


func mistake_kinds() -> Array[String]:
	var out: Array[String] = []
	for entry in mistake_log:
		var kind := str((entry as Dictionary).get("kind", ""))
		if kind != "" and not out.has(kind):
			out.append(kind)
	return out


## 全局 UI 设置（音量/文本速度/全屏），存 user://settings.json
const SETTINGS_PATH := "user://settings.json"
var ui_settings := {
	"text_speed": 1.0,
	"master_volume": 0.8,
	"fullscreen": false,
	"reduce_motion": false,
}


## 设置页「减少动效」：开时所有转场/淡入淡出即时完成（UI 设计系统 §5）
func is_reduce_motion() -> bool:
	return bool(ui_settings.get("reduce_motion", false))


func _process(delta: float) -> void:
	play_seconds += delta


# ---------- UI 设置 ----------

func load_settings() -> void:
	if not FileAccess.file_exists(SETTINGS_PATH):
		apply_settings()
		return
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	for key in ui_settings.keys():
		if (parsed as Dictionary).has(key):
			ui_settings[key] = (parsed as Dictionary)[key]
	apply_settings()


func save_settings() -> void:
	DirAccess.make_dir_recursive_absolute(SETTINGS_PATH.get_base_dir())
	var f := FileAccess.open(SETTINGS_PATH, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(ui_settings, "\t"))
	f.close()


func set_setting(key: String, value: Variant) -> void:
	ui_settings[key] = value
	apply_settings()
	save_settings()


func text_speed_multiplier() -> float:
	return clampf(float(ui_settings.get("text_speed", 1.0)), 0.5, 3.0)


## 把设置实际应用到引擎（音量、全屏）
func apply_settings() -> void:
	var volume_db := linear_to_db(clampf(float(ui_settings.get("master_volume", 0.8)), 0.0, 1.0))
	AudioServer.set_bus_volume_db(0, volume_db)
	var want_fullscreen := bool(ui_settings.get("fullscreen", false))
	var mode := DisplayServer.window_get_mode()
	var is_fullscreen := mode == DisplayServer.WINDOW_MODE_FULLSCREEN or mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	if want_fullscreen != is_fullscreen:
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN if want_fullscreen else DisplayServer.WINDOW_MODE_WINDOWED)


func reset_run() -> void:
	flags.clear()
	mistake_log.clear()
	stats = DEFAULT_STATS.duplicate(true)
	unlocked_cards.clear()
	achievements.clear()
	history.clear()
	chapter_title = ""
	script_id = ""
	script_path = ""
	node_id = ""
	pending_return_node = ""
	pending_gameplay_id = ""
	pending_ending_id = ""
	play_seconds = 0.0
	colony_reset()


# ---------- 菌群名单（GDD v4 · A 项） ----------

func colony_reset() -> void:
	colony = DEFAULT_COLONY.duplicate(true)


## 把存档里的 colony 段并进中立默认结构：缺字段补默认、类型不对就丢弃（迁移容错）
func colony_merge(saved: Dictionary) -> void:
	var merged: Dictionary = DEFAULT_COLONY.duplicate(true)
	for key in merged.keys():
		if not saved.has(key):
			continue
		var value: Variant = saved[key]
		match key:
			"slots", "species", "fed_fibers":
				if typeof(value) == TYPE_DICTIONARY:
					merged[key] = (value as Dictionary).duplicate(true)
			"extinct":
				if typeof(value) == TYPE_ARRAY:
					var ids: Array[String] = []
					for raw_id in (value as Array):
						ids.append(str(raw_id))
					merged[key] = ids
			"extinctions":
				if typeof(value) == TYPE_ARRAY:
					var records: Array = []
					for raw_rec in (value as Array):
						if typeof(raw_rec) == TYPE_DICTIONARY:
							records.append((raw_rec as Dictionary).duplicate(true))
					merged[key] = records
			"diversity", "rounds_fed":
				merged[key] = int(clampf(float(value), 0.0, 100.0))
	colony = merged


## 名单里还在的物种（断代的不算）
func colony_alive() -> Array[String]:
	var out: Array[String] = []
	var species: Dictionary = colony.get("species", {})
	var extinct: Array = colony.get("extinct", [])
	for sid in species.keys():
		if not extinct.has(str(sid)):
			out.append(str(sid))
	out.sort()
	return out


## 配餐结算写名单：summary 由 MealPlanModel.colony_summary() 给出
func colony_apply_meal(summary: Dictionary) -> void:
	if summary.is_empty():
		return
	var fed: Dictionary = colony.get("fed_fibers", {})
	var fibers: Dictionary = summary.get("fibers", {})
	for cid in fibers.keys():
		fed[str(cid)] = int(fed.get(str(cid), 0)) + int(fibers[cid])
	colony["fed_fibers"] = fed
	var species: Dictionary = colony.get("species", {})
	var incoming: Dictionary = summary.get("species", {})
	for sid in incoming.keys():
		var rec: Dictionary = species.get(str(sid), {"strains": 1, "fed": 0})
		rec["fed"] = int(rec.get("fed", 0)) + int(incoming[sid])
		if int(rec.get("strains", 0)) <= 0:
			rec["strains"] = 1
		species[str(sid)] = rec
	colony["species"] = species
	colony["rounds_fed"] = int(colony.get("rounds_fed", 0)) + int(summary.get("rounds", 0))
	# 先记改前值：玩家要听到的是「这一顿让菌群变好/变差」，不是「当前是多少」——
	# 变化量为 0 时不响（没变化就别给反馈），这条语义在 AudioManager 里。
	var div_before := int(colony.get("diversity", 0))
	colony["diversity"] = clampi(div_before + int(summary.get("diversity_delta", 0)), 0, 100)
	AudioManager.play_colony_delta(int(colony["diversity"]) - div_before)


## 名单 → 玩法加成。**空名单必须返回全 0**（默认值 = 现状，不改任何既有数值）
func colony_bonus() -> Dictionary:
	var alive := colony_alive()
	var species: Dictionary = colony.get("species", {})
	var fed_total := 0
	var fed_fibers: Dictionary = colony.get("fed_fibers", {})
	for cid in fed_fibers.keys():
		fed_total += int(fed_fibers[cid])
	# 科学口径：产丁酸/屏障的菌上工 → 屏障；乙酸供其他菌做原料 → 免疫缓冲；
	# 名单还剩几种 → 洪水那晚的恢复上限（断代的不算，这是第三章的机制答案）。
	var butyrate_up := 0.0
	for sid in alive:
		if str(sid) == "dingding":
			butyrate_up += 1.0
	return {
		"barrier": clampf(float(alive.size()) * 1.0 + butyrate_up, 0.0, 6.0),
		"immune": clampf(float(alive.size()) * 0.5 + float(fed_total) * 0.2, 0.0, 6.0),
		"recovery": clampf(float(alive.size()) * 3.0, 0.0, 12.0),
		"diversity": clampf(float(alive.size()) * 2.0 + float(fed_total) * 0.5, 0.0, 20.0),
		"fed_rounds": int(colony.get("rounds_fed", 0)),
	}


## 名单里最弱的一支（投料最少 / 未投料的优先）——断代时从这里挑
func colony_weakest() -> String:
	var alive := colony_alive()
	if alive.is_empty():
		return ""
	var species: Dictionary = colony.get("species", {})
	var weakest := ""
	var weakest_fed := 1 << 30
	for sid in alive:
		var fed := int((species.get(sid, {}) as Dictionary).get("fed", 0))
		if fed < weakest_fed:
			weakest_fed = fed
			weakest = sid
	return weakest


## 断代（GDD v4 · E 项）：永久、跨章、不可撤销。返回是否真的发生了断代。
## 断代后 colony_bonus() 会把它排除（colony_alive() 不吃 extinct），断代不只是个标签。
func colony_extinct(species_id: String, reason: String = "") -> bool:
	var sid := str(species_id)
	if sid == "" or colony.get("extinct", []).has(sid):
		return false
	var extinct: Array = colony.get("extinct", [])
	extinct.append(sid)
	colony["extinct"] = extinct
	var records: Array = colony.get("extinctions", [])
	records.append({"species": sid, "reason": reason, "chapter": int(flags.get("ch3_chapter", 0))})
	colony["extinctions"] = records
	# 给测试/城志一个稳定可断言的旗标（跨重开由存档保证）
	flags["colony_extinct_last"] = sid
	flags["colony_extinct_reason"] = reason
	flags["colony_extinct_count"] = extinct.size()
	# 断代这一声一个存档只该响一次：上面「已经断过就 return false」把那道门挡住了，
	# 所以放在这里不会重复播。
	AudioManager.play_sfx("extinct")
	var species: Dictionary = colony.get("species", {})
	if species.has(sid):
		var rec: Dictionary = species[sid]
		rec["strains"] = 0
		species[sid] = rec
		colony["species"] = species
	save_game()
	return true


## 城志数据层（GDD v4 · B 项）：三栏内容全部由这里出，UI 只负责排版填空。
## 名字一律从数据文件反查（deck_builder 的 species / chapter1 的 food_cards），代码里不写死。
func colony_report() -> Dictionary:
	var names := _display_names()
	var alive := colony_alive()
	var extinct: Array = colony.get("extinct", [])
	var fed_fibers: Dictionary = colony.get("fed_fibers", {})
	var species: Dictionary = colony.get("species", {})
	var fed_rows: Array = []
	for cid in fed_fibers.keys():
		fed_rows.append({
			"id": str(cid),
			"name": str(names.get(str(cid), cid)),
			"times": int(fed_fibers[cid]),
			"danger": str(cid) in ["oil_drop", "syrup"],
		})
	fed_rows.sort_custom(func(a, b): return int(a["times"]) > int(b["times"]))
	var workers: Array = []
	for sid in species.keys():
		var rec: Dictionary = species[sid]
		workers.append({
			"id": str(sid),
			"name": str(names.get(str(sid), sid)),
			"fed": int(rec.get("fed", 0)),
			"strains": int(rec.get("strains", 0)),
			"extinct": extinct.has(str(sid)),
		})
	workers.sort_custom(func(a, b): return int(a["fed"]) > int(b["fed"]))
	var mistakes: Dictionary = {}
	for entry in mistake_log:
		var kind := str((entry as Dictionary).get("kind", ""))
		mistakes[kind] = int(mistakes.get(kind, 0)) + 1
	return {
		"fed": fed_rows,
		"workers": workers,
		"alive": alive,
		"extinct": extinct.duplicate(),
		"extinctions": (colony.get("extinctions", []) as Array).duplicate(true),
		"diversity": int(colony.get("diversity", 0)),
		"rounds_fed": int(colony.get("rounds_fed", 0)),
		"mistakes": mistakes,
		"cards_unlocked": unlocked_cards.size(),
		"bonus": colony_bonus(),
	}


## 显示名反查（物种 id + 纤维卡 id → 中文名），结果缓存
var _name_cache: Dictionary = {}


func _display_names() -> Dictionary:
	if not _name_cache.is_empty():
		return _name_cache
	var cache := {}
	var deck_path := "res://data/deck_builder.json"
	if FileAccess.file_exists(deck_path):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(deck_path))
		if typeof(parsed) == TYPE_DICTIONARY:
			for item in ((parsed as Dictionary).get("species", []) as Array):
				if typeof(item) == TYPE_DICTIONARY:
					cache[str((item as Dictionary).get("id", ""))] = str((item as Dictionary).get("name", ""))
	var chapter := CHAPTER1_SCRIPT
	if FileAccess.file_exists(chapter):
		var parsed2: Variant = JSON.parse_string(FileAccess.get_file_as_string(chapter))
		if typeof(parsed2) == TYPE_DICTIONARY:
			var gameplay: Variant = (parsed2 as Dictionary).get("gameplay", {})
			if typeof(gameplay) == TYPE_DICTIONARY:
				var cards: Variant = (gameplay as Dictionary).get("food_cards", {})
				if typeof(cards) == TYPE_DICTIONARY:
					for cid in (cards as Dictionary).keys():
						var card: Variant = (cards as Dictionary)[cid]
						if typeof(card) == TYPE_DICTIONARY:
							cache[str(cid)] = str((card as Dictionary).get("name", cid))
	_name_cache = cache
	return cache


## 开新档：优先第一章正式剧本，没有则用技术示例剧本。返回实际使用的剧本路径。
func start_new_run(path: String = "") -> String:
	reset_run()
	var chosen := path
	if chosen == "":
		chosen = CHAPTER1_SCRIPT if FileAccess.file_exists(CHAPTER1_SCRIPT) else SAMPLE_SCRIPT
	self.script_path = chosen
	self.script_id = chosen.get_file().get_basename()
	save_game()
	return chosen


# ---------- 旗标 / 数值 ----------

func set_flag(key: String, value: Variant = true) -> void:
	flags[key] = value
	flag_changed.emit(key, value)


func get_flag(key: String, default: Variant = false) -> Variant:
	return flags.get(key, default)


func change_stat(key: String, delta: float) -> float:
	var cur := float(stats.get(key, 50.0))
	return set_stat(key, cur + delta)


func set_stat(key: String, value: float) -> float:
	var clamped := clampf(value, 0.0, 100.0)
	stats[key] = clamped
	stat_changed.emit(key, clamped)
	return clamped


func get_stat(key: String) -> float:
	return float(stats.get(key, 0.0))


## 统一的效果入口：{"flags":{"key":value}, "stats":{"balance":-6, "barrier":{"add":4}或{"set":60}}}
## 剧情脚本与玩法段共用，保证同一份数值口径。
func apply_effects(effects: Variant) -> void:
	if typeof(effects) != TYPE_DICTIONARY:
		return
	var e: Dictionary = effects
	var raw_flags: Variant = e.get("flags", {})
	if typeof(raw_flags) == TYPE_DICTIONARY:
		for k in raw_flags.keys():
			set_flag(str(k), raw_flags[k])
			if str(k) == "card_unlocked":
				unlock_card(str(raw_flags[k]))
	var raw_stats: Variant = e.get("stats", {})
	if typeof(raw_stats) != TYPE_DICTIONARY:
		return
	for k in raw_stats.keys():
		var v: Variant = raw_stats[k]
		if typeof(v) == TYPE_DICTIONARY:
			if v.has("set"):
				set_stat(str(k), float(v["set"]))
			if v.has("add"):
				change_stat(str(k), float(v["add"]))
		else:
			change_stat(str(k), float(v))


## HUD 用的数值文本（三色编码 + 深底可读性，见 Palette.HUD_TEXT_*）
## with_colony=true 时即使还没写过这两个键也显示（第三章结局页：科普要展示的正是多样性与恢复）
func stats_bbcode(with_colony: bool = false) -> String:
	# HUD 药丸口径（美术 §7）：平时白字，越界才转红——不做「永远红」的展示
	var balance := roundi(get_stat("balance"))
	var barrier := roundi(get_stat("barrier"))
	var stress := roundi(get_stat("stress"))
	var normal := "#ECEFF1"
	var bad := "#E85C8A"
	var parts: Array[String] = []
	parts.append("[color=%s]平衡 %d[/color]" % [bad if balance < 40 else normal, balance])
	parts.append("[color=%s]屏障 %d[/color]" % [bad if barrier < 40 else normal, barrier])
	parts.append("[color=%s]压力 %d[/color]" % [bad if stress > 60 else normal, stress])
	# 第三章落结局后多两个键（洪水玩法写的）：多样性 / 恢复，结局页一并展示。
	# 第三章起始三键是 health 30 / recovery 0 / diversity 70，缺键时按起始值兜底，不显示 0 误导玩家。
	if with_colony or stats.has("diversity"):
		parts.append("[color=%s]多样性 %d[/color]" % [normal, roundi(float(stats.get("diversity", 70.0)))])
	if with_colony or stats.has("recovery"):
		parts.append("[color=%s]恢复 %d[/color]" % [normal, roundi(float(stats.get("recovery", 0.0)))])
	return "   ".join(parts)


func log_choice(node: String, choice_text: String) -> void:
	var entry := {
		"node": node,
		"choice": choice_text,
		"at": Time.get_unix_time_from_system(),
	}
	history.append(entry)
	choice_logged.emit(entry)


# ---------- 科学卡 / 图鉴 ----------

func unlock_card(card_id: String) -> bool:
	if card_id == "" or unlocked_cards.has(card_id):
		return false
	unlocked_cards[card_id] = true
	return true


func is_card_unlocked(card_id: String) -> bool:
	return unlocked_cards.has(card_id)


func unlocked_card_count() -> int:
	return unlocked_cards.size()


# ---------- 成就 ----------

func achievement_title(achievement_id: String) -> String:
	if not FileAccess.file_exists(ACHIEVEMENTS_PATH):
		return achievement_id
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ACHIEVEMENTS_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return achievement_id
	for item in (parsed as Dictionary).get("achievements", []):
		if str((item as Dictionary).get("id", "")) == achievement_id:
			return str((item as Dictionary).get("title", achievement_id))
	return achievement_id


func unlock_achievement(achievement_id: String) -> bool:
	if achievement_id == "" or achievements.has(achievement_id):
		return false
	achievements[achievement_id] = true
	achievement_unlocked.emit(achievement_id, achievement_title(achievement_id))
	save_game()
	return true


func achievement_count() -> int:
	return achievements.size()


func achievement_total() -> int:
	if not FileAccess.file_exists(ACHIEVEMENTS_PATH):
		return 0
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(ACHIEVEMENTS_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return 0
	return ((parsed as Dictionary).get("achievements", []) as Array).size()

func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"script_id": script_id,
		"script_path": script_path,
		"node_id": node_id,
		"chapter_title": chapter_title,
		"flags": flags.duplicate(true),
		"stats": stats.duplicate(true),
		"history": history.duplicate(true),
		"unlocked_cards": unlocked_cards.duplicate(true),
		"achievements": achievements.duplicate(true),
		"colony": colony.duplicate(true),
		"opening_seen": opening_seen.duplicate(true),
		"play_seconds": play_seconds,
		"pending_ending_id": pending_ending_id,
		"saved_at": Time.get_datetime_string_from_system(),
	}


func apply_dict(d: Dictionary) -> void:
	script_id = str(d.get("script_id", ""))
	script_path = str(d.get("script_path", ""))
	node_id = str(d.get("node_id", ""))
	chapter_title = str(d.get("chapter_title", ""))
	var saved_flags: Variant = d.get("flags", {})
	flags = saved_flags.duplicate(true) if typeof(saved_flags) == TYPE_DICTIONARY else {}
	stats = DEFAULT_STATS.duplicate(true)
	var saved_stats: Variant = d.get("stats", {})
	if typeof(saved_stats) == TYPE_DICTIONARY:
		for k in saved_stats.keys():
			stats[str(k)] = clampf(float(saved_stats[k]), 0.0, 100.0)
	var saved_history: Variant = d.get("history", [])
	history = saved_history.duplicate(true) if typeof(saved_history) == TYPE_ARRAY else []
	var saved_cards: Variant = d.get("unlocked_cards", {})
	unlocked_cards = saved_cards.duplicate(true) if typeof(saved_cards) == TYPE_DICTIONARY else {}
	var saved_achievements: Variant = d.get("achievements", {})
	achievements = saved_achievements.duplicate(true) if typeof(saved_achievements) == TYPE_DICTIONARY else {}
	play_seconds = float(d.get("play_seconds", 0.0))
	pending_ending_id = str(d.get("pending_ending_id", ""))
	# 存档迁移：v1 没有 colony 段，载入后补中性默认（行为与旧版逐位一致）
	colony_reset()
	var saved_seen: Variant = d.get("opening_seen", {})
	opening_seen = (saved_seen as Dictionary).duplicate(true) if typeof(saved_seen) == TYPE_DICTIONARY else {}
	var saved_colony: Variant = d.get("colony", null)
	if typeof(saved_colony) == TYPE_DICTIONARY:
		colony_merge(saved_colony)


func save_game() -> bool:
	if trial_mode:
		return true  # 体验模式不覆盖正式进度
	DirAccess.make_dir_recursive_absolute(_save_dir())
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		push_warning("存档写入失败：%s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify(to_dict(), "\t"))
	f.close()
	return true


func has_save(slot: int = -1) -> bool:
	if slot < 0:
		return FileAccess.file_exists(save_path)
	return FileAccess.file_exists(slot_path(slot))


func reload_slot_path() -> void:
	save_path = slot_path(current_slot)


func load_game(slot: int = -1) -> bool:
	if slot > 0:
		select_slot(slot)
	if not has_save():
		return false
	var f := FileAccess.open(save_path, FileAccess.READ)
	if f == null:
		push_warning("存档读取失败：%s" % error_string(FileAccess.get_open_error()))
		return false
	var txt := f.get_as_text()
	f.close()
	var parsed: Variant = JSON.parse_string(txt)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("存档损坏，不是合法 JSON")
		return false
	apply_dict(parsed)
	return true


func delete_save() -> void:
	if has_save():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
