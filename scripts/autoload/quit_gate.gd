extends Node
## 退出闸门（QuitGate）：**游戏里所有「退出」入口都走这里**。
##
## 必须先播完鸣谢（游戏内版 38.000s = 1140 帧 @30fps），播完才退出；
## 播放期间不接受任何跳过输入（ESC / 回车 / 点击全部被 credits_roll 吃掉）。
##
## 为什么单独一个 autoload：窗口关闭请求是 `NOTIFICATION_WM_CLOSE_REQUEST`，
## 只有活着且不随场景切换销毁的节点才收得到；标题页、结局页、剧情页点退出也必须同一条路。
##
## 可测性：真正调 `get_tree().quit()` 的地方**只有 `_do_quit()` 一处**，它同时给 `quit_calls` 计数。
## 测试模式下只记数不真退出 —— 于是「播放未结束时 quit() 被调用」可以被断言成红。

const RollScript := preload("res://scripts/ui/credits_roll.gd")
## 游戏内鸣谢时长（秒）：1140 帧 @30fps。
## 换幕能压进 24s，连续滚动压不进（内容总高约 3460 设计 px，24s 就是 180 px/s，字会飞）。
## 11-01 17:4x：鸣谢加了支持单位 logo 墙，内容高约 3910，按原速比例 38→43s。
const ROLL_DURATION := 43.0
## 测试模式下的时长：只改时长，不改「播完才退」的语义
const TEST_DURATION := 0.05
## 死锁保底：鸣谢 finished 没发出来（脚本出错、节点被意外销毁）时，
## 窗口会永远关不掉。超过这个时长就强制退出——**宁可少播一段，也不能卡死不能关**。
## 60s 而不是 40s：游戏内鸣谢 38s，加上首帧加载与素材预热，40s 的余量只剩 2s，
## 换台慢的机器会把正常播放误杀成「超时强制退出」——少播一段也算事故。留 22s 余量。
const WATCHDOG_S := 66.0   # ≥ ROLL_DURATION + 16 的队规；43 + 16 = 59，取 66 留余量

## 测试开关与计数（静态，SelfTest 直接读）
static var test_mode := false
static var quit_calls := 0
static var finished_count := 0
static var watchdog_fired := 0

var _roll: Node = null
var _playing := false
var _watchdog: SceneTreeTimer = null


func _ready() -> void:
	# 自己接管窗口关闭，不让引擎直接退
	get_tree().set_auto_accept_quit(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		request_quit()


func is_playing() -> bool:
	return _playing


## 唯一入口：不播完不退出。播放中重复请求一律忽略（连点关闭也只播一次）
func request_quit() -> void:
	if _playing:
		return
	_playing = true
	_roll = RollScript.new()
	_roll.duration = TEST_DURATION if test_mode else ROLL_DURATION
	_roll.finished.connect(_on_roll_finished)
	get_tree().root.add_child(_roll)
	# 死锁保底：正常路径下这个定时器会随播放结束一起作废
	if not test_mode:
		_watchdog = get_tree().create_timer(WATCHDOG_S, true, false, true)
		_watchdog.timeout.connect(_on_watchdog)


## 超时兜底：强制退出（少播一段也强过关不掉窗口）
func _on_watchdog() -> void:
	if not _playing:
		return
	watchdog_fired += 1
	push_warning("[QuitGate] 鸣谢超过 %.0fs 仍未结束，强制退出" % WATCHDOG_S)
	_playing = false
	if _roll != null and is_instance_valid(_roll):
		_roll.queue_free()
	_roll = null
	_do_quit()


func _on_roll_finished() -> void:
	finished_count += 1
	_playing = false
	_roll = null
	_cancel_watchdog()
	_do_quit()


func _cancel_watchdog() -> void:
	if _watchdog != null:
		# SceneTreeTimer 不能主动销毁；把它的回调摘掉，到点也不做事
		if _watchdog.timeout.is_connected(_on_watchdog):
			_watchdog.timeout.disconnect(_on_watchdog)
		_watchdog = null


## 真正退出的**唯一**调用点（测试可断言它的调用时机）
func _do_quit() -> void:
	quit_calls += 1
	if test_mode:
		return
	get_tree().quit()


## 测试用：拿到当前鸣谢节点（SelfTest 用它 finish_now() 走完播放）
func current_roll() -> Node:
	return _roll


## 测试用：清零计数并复位状态（不影响正在播的节点，测试自己负责收尾）
func reset_test_state() -> void:
	test_mode = true
	quit_calls = 0
	finished_count = 0
	watchdog_fired = 0
	_playing = false
	_roll = null
	# 保底定时器也要断干净：上一轮测试留下的 timer 如果还接着回调，
	# 下一轮会在不相干的地方凭空 +1，断言就变成测「上一轮」而不是「这一轮」
	_cancel_watchdog()
