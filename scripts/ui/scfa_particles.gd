class_name ScfaParticles
extends Control
## 标题页 SCFA 白点粒子：沿美术标好的「暗通道」方向（左下 → 右上）流动。
## 纯代码粒子，不依赖贴图；数量/速度可调。

const DOTS := 18
const START := Vector2(760, 486)
const END := Vector2(1150, 168)
const BASE_ALPHA := 0.85

var _dots: Array[ColorRect] = []
var _progress: Array[float] = []
var _speed: Array[float] = []
var _offset: Array[Vector2] = []
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rng.randomize()
	for i in DOTS:
		var dot := ColorRect.new()
		dot.size = Vector2(_rng.randf_range(3.0, 6.0), _rng.randf_range(3.0, 6.0))
		dot.color = Color(0.95, 0.97, 1.0, 0.0)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(dot)
		_dots.append(dot)
		_progress.append(_rng.randf())
		_speed.append(_rng.randf_range(0.05, 0.12))
		_offset.append(Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-10, 10)))
	set_process(true)


func _process(delta: float) -> void:
	for i in _dots.size():
		_progress[i] += _speed[i] * delta
		if _progress[i] > 1.0:
			_progress[i] = 0.0
			_offset[i] = Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-10, 10))
		var t := _progress[i]
		var pos := START.lerp(END, t) + _offset[i]
		var dot := _dots[i]
		dot.position = pos
		# 两端淡入淡出，避免突然出现
		var alpha := BASE_ALPHA * sin(t * PI)
		dot.color.a = clampf(alpha, 0.0, 1.0)
