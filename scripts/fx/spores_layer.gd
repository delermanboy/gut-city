extends Node2D
class_name SporesLayer
## 确定性孢子层（启动演出用）。
## 为什么不用 CPUParticles2D：粒子走物理时间，无法 seek 到指定时刻，出「0.5s / 1.2s」这类
## 精确帧会漂；这里位置 = f(t)，任意 t 都能画出同一帧，实拍与游戏内完全一致，且不占物理帧。
## 观感与粒子一致：两层不同速度 = 视差；每粒独立相位做微闪。

@export var count: int = 22
@export var radius_min: float = 0.8
@export var radius_max: float = 1.4
@export var speed: float = 6.0
@export var alpha_min: float = 0.10
@export var alpha_max: float = 0.18
@export var area: Vector2 = Vector2(1280, 720)
@export var drift_dir: Vector2 = Vector2(1.0, 0.35)
@export var spore_color: Color = Color("#F3E4C2")
@export var rng_seed: int = 20261101

var _t: float = 0.0
var _dots: Array[Dictionary] = []


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	for i in count:
		var dir := (drift_dir + Vector2(rng.randf_range(-0.25, 0.25), rng.randf_range(-0.15, 0.35))).normalized()
		_dots.append({
			"p": Vector2(rng.randf() * area.x, rng.randf() * area.y),
			"r": rng.randf_range(radius_min, radius_max),
			"a": rng.randf_range(alpha_min, alpha_max),
			"ph": rng.randf() * TAU,
			"sp": speed * rng.randf_range(0.75, 1.25),
			"dir": dir,
		})


## 由外部驱动时间（秒）；同一 t 永远画出同一帧。
func set_time(t: float) -> void:
	_t = t
	queue_redraw()


func _draw() -> void:
	for d in _dots:
		var p: Vector2 = (d["p"] as Vector2) + (d["dir"] as Vector2) * float(d["sp"]) * _t
		p.x = fposmod(p.x, area.x)
		p.y = fposmod(p.y, area.y)
		var twinkle: float = 0.82 + 0.18 * sin(TAU * (_t / 3.0) + float(d["ph"]))
		var c := spore_color
		c.a = float(d["a"]) * twinkle
		draw_circle(p, float(d["r"]), c)
