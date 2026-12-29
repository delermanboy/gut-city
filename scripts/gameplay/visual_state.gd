class_name BridgeVisualState
extends Node
## 三桥视觉状态节点（QA 断言入口，节点名固定为 VisualState）。
## 场景把它挂在 BridgeBalance 下，bridge_balance.gd 每次刷新时写入；阈值来自 chapter2.json 的 visual_thresholds。

var barrier := 0
var immune := 0
var brain := 0
var seep := false
var breach := false
var rain := false
var patrol_low := false
var patrol_warn := false
var patrol_overload := false


func apply(state: Dictionary) -> void:
	barrier = int(state.get("barrier", 0))
	immune = int(state.get("immune", 0))
	brain = int(state.get("brain", 0))
	seep = bool(state.get("seep", false))
	breach = bool(state.get("break", false))
	rain = bool(state.get("rain", false))
	patrol_low = bool(state.get("patrol_low", false))
	patrol_warn = bool(state.get("patrol_warn", false))
	patrol_overload = bool(state.get("patrol_overload", false))
