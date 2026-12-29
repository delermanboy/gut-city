extends CanvasLayer
## 场景流：统一淡入淡出切换，切换期间拦截输入。
## 场景只有这五个，路径集中在这里，避免各处硬编码。

signal scene_changed(path: String)

const TITLE := "res://scenes/Title.tscn"
const OPENING := "res://scenes/Opening.tscn"
const STORY := "res://scenes/Story.tscn"
const GAMEPLAY := "res://scenes/MealPlan.tscn"
const BRIDGE_BALANCE := "res://scenes/BridgeBalance.tscn"
const FLOOD_RECOVERY := "res://scenes/FloodRecovery.tscn"
const COLONY := "res://scenes/ColonyPrototype.tscn"
const CHRONICLE := "res://scenes/Chronicle.tscn"
const ENDING := "res://scenes/Ending.tscn"
const CHAPTER_POINTS := "res://scenes/ChapterPoints.tscn"

var busy := false
## busy 期间再来的请求不丢弃，排队等这次转场收尾后执行（否则就是「点了没反应」）
var _pending_path := ""
var _pending_duration := 0.2
## 转场令牌：每次 goto_scene 自增，看门狗只在「令牌还是最新的那一次」时才允许强制复位。
## 没有这个令牌，前一次转场武装的 5 秒看门狗会在后一次转场跑到一半时误报「切换超时未完成」，
## 顺手把 busy 和黑幕清掉，让第二个转场挤进来（实测：Notice 那次武装的看门狗在 Title 转场中途炸）。
var _transition_id := 0

var _veil: ColorRect


func _ready() -> void:
	layer = 128
	# 转场计时不能受暂停影响：任何场景把树暂停了，淡入淡出的 tween 也不能停，
	# 否则 await 永远不返回 → busy 卡死 → 全屏点击被吞（测试员实测「标题之后按钮全失灵」）。
	process_mode = Node.PROCESS_MODE_ALWAYS
	_veil = ColorRect.new()
	_veil.name = "FadeVeil"
	_veil.color = Color(0.0, 0.0, 0.0, 0.0)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_veil)
	if _has_user_arg("--codex-audit"):
		_run_codex_audit.call_deferred()
	_arm_debug_goto()


## 调试入口（长期保留，验收用，不是临时钩子）：
##   godot --path . --resolution 1920x1080 -- --goto=bridge|meal|story|colony|chronicle|ending|title
## 等真实流程走到标题页之后再跳，避免被 Splash 自己的跳转覆盖。
func _has_user_arg(flag: String) -> bool:
	for raw in OS.get_cmdline_user_args():
		if str(raw) == flag:
			return true
	return false


## 图鉴版式运行时自检（门禁 §3.2）：
##   godot --path . --headless -- --codex-audit
## 直接实例化 Codex.tscn（这一屏是剧情页上的覆盖层，不依赖剧情状态），逐章逐卡、
## 已解锁/未解锁两种状态各查一遍，打印每个文字控件的 rect/need_w/clipped 与 SUMMARY；
## 有 FAIL 退出码 1，全过退出码 0。
func _run_codex_audit() -> void:
	await get_tree().process_frame
	var codex: Control = load("res://scenes/Codex.tscn").instantiate()
	codex.name = "CodexAudit"
	add_child(codex)
	var fails: int = await codex.audit_all()
	get_tree().quit(0 if fails == 0 else 1)


func _arm_debug_goto() -> void:
	var target := ""
	for raw in OS.get_cmdline_user_args():
		var arg := str(raw)
		if arg.begins_with("--goto="):
			target = arg.trim_prefix("--goto=")
	if target != "":
		_debug_goto(target)


func _debug_goto(target: String) -> void:
	# 等真实流程自己走到标题页（Splash → 开场 → 标题），再跳目标场景；
	# 转场进行中就排队等，别插到中途——否则会被 Splash 自己的跳转覆盖。
	var deadline := Time.get_ticks_msec() + 30000
	while Time.get_ticks_msec() < deadline:
		var cur := get_tree().current_scene
		if cur != null and str(cur.name) == "Title" and not busy:
			break
		await get_tree().create_timer(0.2).timeout
	GameState.load_settings()
	GameState.select_slot(GameState.current_slot)
	match target:
		"bridge":
			GameState.pending_gameplay_id = "bridge_balance_intro"
			GameState.pending_return_node = ""
			goto_scene(BRIDGE_BALANCE)
		"meal":
			GameState.pending_gameplay_id = "meal_plan_intro"
			GameState.pending_return_node = ""
			goto_scene(GAMEPLAY)
		"story":
			goto_story()
		"codex":
			# 图鉴是剧情场景里的覆盖层（story.gd::_setup_codex），所以先进剧情再开图鉴，
			# 走的就是玩家按「图鉴」按钮那条真实链路，不另建入口。
			goto_story()
			await get_tree().create_timer(1.2).timeout
			var codex_host := get_tree().current_scene
			if codex_host != null and codex_host.has_method("_open_codex"):
				codex_host._open_codex("")
		"colony":
			goto_colony()
		"chronicle":
			goto_chronicle()
		"ending":
			goto_ending()
		"title":
			goto_title()
		_:
			push_warning("[调试] 未知 --goto 目标：%s" % target)


func goto_scene(path: String, duration: float = 0.2) -> void:
	if busy:
		# 不静默丢弃：记下来，这次转场收尾后立刻执行。
		# 老写法 return 在这里会让「回标题 / 再玩一遍」表现为点了没反应。
		_pending_path = path
		_pending_duration = duration
		push_warning("[场景流] 转场进行中，排队：%s" % path)
		return
	if not ResourceLoader.exists(path):
		push_error("场景不存在：%s" % path)
		return
	# 设置页「减少动效」：转场时长归零（UI 设计系统 §5）
	if GameState.is_reduce_motion():
		duration = 0.01
	busy = true
	# 这次转场的令牌：看门狗只认最新一次，旧看门狗醒来直接作废（见 _transition_id 注释）
	_transition_id += 1
	var token := _transition_id
	_veil.mouse_filter = Control.MOUSE_FILTER_STOP
	_arm_watchdog(token)
	await _fade(1.0, duration)
	var err := get_tree().change_scene_to_file(path)
	if err != OK:
		push_error("切换场景失败(%d)：%s" % [err, path])
		await _fade(0.0, duration)
		busy = false
		return
	await get_tree().process_frame
	await get_tree().process_frame
	scene_changed.emit(path)
	# 到达埋点（canary 断言用）：证明「目标场景真的进了树」，而不只是「没报错」。
	# ok=1 才代表 current_scene 确实是这次要去的场景；ok=0 说明切换被别的东西覆盖/失败。
	var reached := get_tree().current_scene
	var reached_ok := reached != null and reached.scene_file_path == path
	print("SCENE_REACHED %s scene=%s ok=%d" % [path,
		str(reached.name) if reached != null else "null", 1 if reached_ok else 0])
	# 标题首帧可见埋点：有开场时 STARTUP_MS 已打在开场首帧，这里补一行 MARK=title_visible 给 QA 断言
	if path == TITLE:
		GameState.report_title_visible(Time.get_ticks_msec())
	await _fade(0.0, duration)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	busy = false
	if _pending_path != "":
		var next_path := _pending_path
		var next_dur := _pending_duration
		_pending_path = ""
		goto_scene(next_path, next_dur)


func goto_title(duration: float = 0.35) -> void:
	await goto_scene(TITLE, duration)


## 开场动画（冷启动第一幕之后；设置页「重看开场」也走这里）
func goto_opening(duration: float = 0.35) -> void:
	await goto_scene(OPENING, duration)


func goto_story(duration: float = 0.35) -> void:
	await goto_scene(STORY, duration)


## 玩法段：按 gameplay_id 分发（配餐 / 三桥 / 洪水恢复）
func goto_gameplay(gameplay_id: String, duration: float = 0.35) -> void:
	GameState.pending_gameplay_id = gameplay_id
	var target := GAMEPLAY
	if gameplay_id.begins_with("bridge_balance"):
		target = BRIDGE_BALANCE
	elif gameplay_id.begins_with("flood_recovery"):
		target = FLOOD_RECOVERY
	await goto_scene(target, duration)


## 菌群构筑（标题页入口 + 主线随时可进，GDD v4 · A：名单跨章存续）
func goto_colony(duration: float = 0.35) -> void:
	await goto_scene(COLONY, duration)


## 城志（GDD v4 · B）：章末复盘页
func goto_chronicle(duration: float = 0.2) -> void:
	await goto_scene(CHRONICLE, duration)


func goto_ending(duration: float = 0.2) -> void:
	await goto_scene(ENDING, duration)


## 章末科学要点滚屏（演出序列）：播完自己进下一章；next_path 带进滚屏场景
func goto_chapter_points(next_path: String, duration: float = 0.3) -> void:
	GameState.pending_chapter_points_next = next_path
	await goto_scene(CHAPTER_POINTS, duration)


## busy 兜底：场景切换任何一步断掉（比如目标场景脚本编译失败），5 秒后强制复位，
## 否则一次坏脚本会伪装成「所有点击都失灵」。
##
## token 是这把看门狗负责的那一次转场的令牌：醒来时如果已经换了新转场（_transition_id 变了）
## 或者这次转场早就收尾（busy=false），就直接作废，什么都不做。
## 老写法不认令牌，前一次转场武装的看门狗会在后一次转场跑到一半时炸：
## 误报「切换超时未完成」→ 清 busy → 清黑幕 → 第二个转场挤进来，屏幕闪白。
func _arm_watchdog(token: int) -> void:
	await get_tree().create_timer(5.0).timeout
	if not busy:
		return
	if token != _transition_id:
		return
	push_warning("[场景流] 切换超时未完成，强制复位 busy")
	busy = false
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil.color = Color(0, 0, 0, 0)


## 淡入淡出：手写逐帧插值，不用 Tween。
## 原因：旧写法 `await tw.finished` 一旦 tween 不跑（暂停 / 被 kill / 节点失效），这个 await
## 永远不返回 → busy 再也撤不掉 → 全屏点击被吞，表现就是「标题之后按钮全失灵」。
## 手写循环只依赖 process_frame（暂停也照常发），墙钟到点必定交还控制权。
func _fade(target_alpha: float, duration: float) -> void:
	var d := maxf(duration, 0.01)
	var start := Time.get_ticks_msec()
	var from := _veil.color.a
	while true:
		var t := float(Time.get_ticks_msec() - start) / (d * 1000.0)
		if t >= 1.0:
			break
		var c := _veil.color
		c.a = lerpf(from, target_alpha, clampf(t, 0.0, 1.0))
		_veil.color = c
		await get_tree().process_frame
	var done := _veil.color
	done.a = target_alpha
	_veil.color = done
