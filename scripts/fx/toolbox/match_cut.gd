extends Control
## 转场库 ③：匹配剪辑对位模板（首尾帧配准参考线）
##
## 给「油滴 → 眼睛」「菌伞 → 城门」这类**形状对位**的剪辑用：
## 把 A（出镜帧）和 B（入镜帧）叠在一起，本模板画出两套参考线 + 实时报「偏移/缩放」，
## 让你在剪辑里把 B 摆到和 A 同一个位置，硬切就看不出来。
##
## 用法：
##   var mc := preload("res://scripts/fx/toolbox/match_cut.gd").new()
##   add_child(mc)
##   mc.use_canvas_size(Vector2(1280, 720))
##   mc.set_anchor_a(Rect2(420, 180, 300, 300))   # A 里那个形状的外接框
##   mc.set_anchor_b(Rect2(470, 210, 260, 260))   # B 里对应的形状
##   mc.report()   # → 打印 dX/dY/scale 建议值
##
## 判据：dX、dY 取整到偶数像素，scale 误差 ≤3% 时人眼在读切点时看不出来。

const COL_A := Color(0.35, 0.88, 0.66, 0.85)     # A=青绿
const COL_B := Color(1.0, 0.68, 0.28, 0.85)      # B=琥珀（主题色对位：菌丝 vs 油）
const COL_GRID := Color(1, 1, 1, 0.18)

var canvas_size := Vector2(1280, 720)
var anchor_a := Rect2()
var anchor_b := Rect2()
var show_thirds := true
var show_center := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func use_canvas_size(s: Vector2) -> void:
	canvas_size = s
	queue_redraw()


func set_anchor_a(r: Rect2) -> void:
	anchor_a = r
	queue_redraw()


func set_anchor_b(r: Rect2) -> void:
	anchor_b = r
	queue_redraw()


## 返回 {dx, dy, scale, note}
func measure() -> Dictionary:
	if anchor_a.size.x <= 0.0 or anchor_b.size.x <= 0.0:
		return {"dx": 0.0, "dy": 0.0, "scale": 1.0, "note": "锚框未设置"}
	var ca := anchor_a.get_center()
	var cb := anchor_b.get_center()
	var scale := anchor_a.size.x / maxf(anchor_b.size.x, 0.001)
	var note := "可以直接硬切"
	if absf(cb.x - ca.x) > 2.0 or absf(cb.y - ca.y) > 2.0 or absf(scale - 1.0) > 0.03:
		note = "先对位：把 B 平移 (%.0f, %.0f)px，缩放 %.3f" % [ca.x - cb.x, ca.y - cb.y, scale]
	return {"dx": ca.x - cb.x, "dy": ca.y - cb.y, "scale": scale, "note": note}


func report() -> String:
	var m := measure()
	print("MATCHCUT dx=%.1f dy=%.1f scale=%.3f | %s" % [m["dx"], m["dy"], m["scale"], m["note"]])
	return str(m["note"])


func _draw() -> void:
	var s := size
	var sx := s.x / canvas_size.x
	var sy := s.y / canvas_size.y
	if show_grid_lines():
		for i in range(1, 4):
			var x := s.x * float(i) / 4.0
			var y := s.y * float(i) / 4.0
			draw_line(Vector2(x, 0), Vector2(x, s.y), Color(1, 1, 1, 0.06), 1.0)
			draw_line(Vector2(0, y), Vector2(s.x, y), Color(1, 1, 1, 0.06), 1.0)
	if show_thirds:
		for i in range(1, 3):
			draw_line(Vector2(s.x * float(i) / 3.0, 0), Vector2(s.x * float(i) / 3.0, s.y), COL_GRID, 1.0)
			draw_line(Vector2(0, s.y * float(i) / 3.0), Vector2(s.x, s.y * float(i) / 3.0), COL_GRID, 1.0)
	if show_center:
		var c := s * 0.5
		draw_line(Vector2(c.x - 24, c.y), Vector2(c.x + 24, c.y), Color(1, 1, 1, 0.5), 1.0)
		draw_line(Vector2(c.x, c.y - 24), Vector2(c.x, c.y + 24), Color(1, 1, 1, 0.5), 1.0)
	_draw_anchor(anchor_a, sx, sy, COL_A, "A")
	_draw_anchor(anchor_b, sx, sy, COL_B, "B")
	# 连线：两个锚中心之间画一条虚线，一眼看出差多少
	if anchor_a.size.x > 0.0 and anchor_b.size.x > 0.0:
		var ca := anchor_a.get_center() * Vector2(sx, sy)
		var cb := anchor_b.get_center() * Vector2(sx, sy)
		var steps := 12
		for i in steps:
			if i % 2 == 1:
				continue
			var p0 := ca.lerp(cb, float(i) / float(steps))
			var p1 := ca.lerp(cb, float(i + 1) / float(steps))
			draw_line(p0, p1, Color(1, 1, 1, 0.55), 1.0)


func show_grid_lines() -> bool:
	return true


func _draw_anchor(r: Rect2, sx: float, sy: float, col: Color, tag: String) -> void:
	if r.size.x <= 0.0:
		return
	var rr := Rect2(r.position * Vector2(sx, sy), r.size * Vector2(sx, sy))
	draw_rect(rr, col, false, 1.5)
	var c := rr.get_center()
	draw_line(Vector2(c.x - 10, c.y), Vector2(c.x + 10, c.y), col, 1.0)
	draw_line(Vector2(c.x, c.y - 10), Vector2(c.x, c.y + 10), col, 1.0)
	var f := ThemeDB.fallback_font
	draw_string(f, rr.position + Vector2(4, 16), tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
