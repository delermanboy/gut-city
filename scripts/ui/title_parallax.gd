extends Control
## 标题主视觉视差：三层按美术给的系数跟随鼠标 + 空闲呼吸，避免整屏死图。
## 层系数：L1 天空 0.2 / L2 菌城 0.5 / L3 前景 1.0（art-style.md §10）。

const FACTORS := {"L1": 0.2, "L1b": 0.2, "L2": 0.5, "L3": 1.0}
const MOUSE_RANGE := 20.0
const IDLE_RANGE := 5.0
## 油滴层专属浮动：±6px / 3.2s 周期
const DROP_AMPLITUDE := 6.0
const DROP_PERIOD := 3.2

var _base: Dictionary = {}
var _target := Vector2.ZERO
var _time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for layer_name in FACTORS.keys():
		var layer := get_node_or_null(layer_name) as TextureRect
		if layer != null:
			_base[layer_name] = layer.position
	set_process(true)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		var viewport_size := get_viewport_rect().size
		if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
			return
		var relative: Vector2 = motion.position / viewport_size - Vector2(0.5, 0.5)
		_target = Vector2(clampf(relative.x * 2.0, -1.0, 1.0), clampf(relative.y * 2.0, -1.0, 1.0))


func _process(delta: float) -> void:
	_time += delta
	var idle := Vector2(sin(_time * 0.35), cos(_time * 0.27))
	for layer_name in FACTORS.keys():
		var layer := get_node_or_null(layer_name) as TextureRect
		if layer == null:
			continue
		var factor := float(FACTORS[layer_name])
		var offset := -_target * MOUSE_RANGE * factor + idle * IDLE_RANGE * factor
		if layer_name == "L1b":
			offset.y += sin(_time * TAU / DROP_PERIOD) * DROP_AMPLITUDE
		layer.position = (_base[layer_name] as Vector2) + offset
