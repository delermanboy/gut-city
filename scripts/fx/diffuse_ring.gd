extends Node2D
class_name DiffuseRing
## 洇散细环：像墨在水里扩散的一圈细线，给徽章浮出收边。
## 只画 1 条 draw_arc，不用 glow 后处理（UI 设计系统 v2 禁外发光）。
## 参数由外部按时间给定，因此同样可 seek。

var center: Vector2 = Vector2.ZERO
var base_radius: float = 120.0
var scale_now: float = 1.0
var ring_alpha: float = 0.0
var line_width: float = 1.5
var ring_color: Color = Color("#F3E4C2")
var segments: int = 96


func setup(c: Vector2, base_r: float, w: float = 1.5, col: Color = Color("#F3E4C2")) -> void:
	center = c
	base_radius = base_r
	line_width = w
	ring_color = col


func set_state(scale_k: float, a: float) -> void:
	scale_now = scale_k
	ring_alpha = a
	queue_redraw()


func _draw() -> void:
	if ring_alpha <= 0.002:
		return
	var c := ring_color
	c.a = clampf(ring_alpha, 0.0, 1.0)
	draw_arc(center, base_radius * scale_now, 0.0, TAU, segments, c, line_width, true)
